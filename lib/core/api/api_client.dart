import 'dart:async';
import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A failed API call, with the message to show the user.
class ApiException implements Exception {
  const ApiException(this.message, {this.status, this.fields = const {}});

  final String message;

  /// HTTP status; null when the server was not reached.
  final int? status;

  /// Validation errors by field (`errors` in the response).
  final Map<String, String> fields;

  bool get unauthorized => status == 401;
  bool get offline => status == null;

  @override
  String toString() => message;
}

/// HTTP client for the FurrCrew API, mirroring the web portal's
/// `apiFetch`: cookie session, `X-XSRF-TOKEN` from the `XSRF-TOKEN`
/// cookie, the user's time zone, and one refresh-and-retry on 401.
class ApiClient {
  ApiClient({
    required this.baseUrl,
    required CookieJar jar,
    HttpClientAdapter? adapter,
  }) : _jar = jar,
       _dio = Dio(
         BaseOptions(
           baseUrl: baseUrl,
           connectTimeout: const Duration(seconds: 15),
           receiveTimeout: const Duration(seconds: 30),
           sendTimeout: const Duration(seconds: 30),
           // Status codes are handled here, not thrown by Dio.
           validateStatus: (_) => true,
           headers: const {
             'Accept': 'application/json',
             'Content-Type': 'application/json',
             'X-Client-Type': 'web',
           },
         ),
       ) {
    if (adapter != null) _dio.httpClientAdapter = adapter;
    _dio.interceptors.add(CookieManager(jar));
  }

  final String baseUrl;
  final CookieJar _jar;
  final Dio _dio;

  /// Called when the session can't be refreshed; the app signs out.
  void Function()? onSessionExpired;

  Future<void>? _csrfLoading;
  Future<bool>? _refreshing;

  /// Calls that must not trigger a refresh: they run before there is a
  /// session, or are the refresh itself.
  static const _noRefresh = {
    '/api/auth/csrf',
    '/api/auth/refresh',
    '/api/auth/login/phone',
    '/api/auth/resend/code',
    '/api/auth/verify/code',
    '/api/auth/logout',
  };

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send('GET', path, query: query);

  Future<dynamic> post(String path, {Object? data}) =>
      _send('POST', path, data: data);

  Future<dynamic> put(String path, {Object? data}) =>
      _send('PUT', path, data: data);

  Future<dynamic> patch(String path, {Object? data}) =>
      _send('PATCH', path, data: data);

  Future<dynamic> delete(String path, {Object? data}) =>
      _send('DELETE', path, data: data);

  /// Raw bytes of a file (images behind the session cookie); null when
  /// it can't be loaded.
  Future<Uint8List?> bytes(String path) async {
    try {
      final res = await _dio.get<List<int>>(
        path,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {'X-XSRF-TOKEN': ?await _cookie('XSRF-TOKEN')},
        ),
      );
      final s = res.statusCode ?? 0;
      final data = res.data;
      if (s < 200 || s >= 300 || data == null || data.isEmpty) return null;
      return Uint8List.fromList(data);
    } on DioException {
      return null;
    }
  }

  /// Forgets the session cookies (after logout or expiry).
  Future<void> clearSession() => _jar.deleteAll();

  Future<dynamic> _send(
    String method,
    String path, {
    Object? data,
    Map<String, dynamic>? query,
    bool retry = true,
  }) async {
    final token = await _csrfToken();
    final res = await _request(
      path,
      data: data,
      query: query,
      options: Options(
        method: method,
        headers: {'X-XSRF-TOKEN': ?token, 'TZ': ?_timeZone()},
      ),
    );
    final status = res.statusCode ?? 0;

    if (status == 401 && retry && !_noRefresh.contains(path)) {
      if (await _refresh()) {
        return _send(method, path, data: data, query: query, retry: false);
      }
      onSessionExpired?.call();
      throw const ApiException(
        'Session expired. Please log in again.',
        status: 401,
      );
    }
    if (status < 200 || status >= 300) throw _failure(res);
    return res.data;
  }

  Future<Response<dynamic>> _request(
    String path, {
    Object? data,
    Map<String, dynamic>? query,
    required Options options,
  }) async {
    try {
      return await _dio.request<dynamic>(
        path,
        data: data,
        queryParameters: query,
        options: options,
      );
    } on DioException catch (e) {
      throw ApiException(switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout =>
          'The server is taking too long. Please try again.',
        _ => "Can't reach FurrCrew. Check your internet connection.",
      });
    }
  }

  /// The `XSRF-TOKEN` cookie, fetched from `/api/auth/csrf` when missing.
  Future<String?> _csrfToken() async {
    var token = await _cookie('XSRF-TOKEN');
    if (token != null) return token;
    await (_csrfLoading ??= _loadCsrf().whenComplete(
      () => _csrfLoading = null,
    ));
    return _cookie('XSRF-TOKEN');
  }

  Future<void> _loadCsrf() async {
    try {
      await _dio.get<dynamic>('/api/auth/csrf');
    } on DioException {
      // The real call will report the network problem.
    }
  }

  Future<String?> _cookie(String name) async {
    final cookies = await _jar.loadForRequest(Uri.parse(baseUrl));
    for (final c in cookies) {
      if (c.name == name && c.value.isNotEmpty) return c.value;
    }
    return null;
  }

  /// One refresh at a time, however many calls got a 401 together.
  Future<bool> _refresh() =>
      _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<bool> _doRefresh() async {
    final token = await _cookie('XSRF-TOKEN');
    try {
      final res = await _dio.post<dynamic>(
        '/api/auth/refresh',
        options: Options(headers: {'X-XSRF-TOKEN': ?token}),
      );
      final s = res.statusCode ?? 0;
      return s >= 200 && s < 300;
    } on DioException {
      return false;
    }
  }

  /// The first validation error, else `message`, as the web shows it.
  static ApiException _failure(Response<dynamic> res) {
    final status = res.statusCode;
    final body = res.data;
    if (body is Map) {
      final fields = <String, String>{};
      final errors = body['errors'];
      if (errors is Map) {
        errors.forEach((k, v) {
          final text = v is List ? (v.isEmpty ? '' : '${v.first}') : '$v';
          if (text.isNotEmpty) fields['$k'] = text;
        });
      }
      final message = fields.isNotEmpty
          ? fields.values.first
          : body['message'] is String && (body['message'] as String).isNotEmpty
          ? body['message'] as String
          : _fallback(status);
      return ApiException(message, status: status, fields: fields);
    }
    return ApiException(_fallback(status), status: status);
  }

  static String _fallback(int? status) => switch (status) {
    401 => 'Session expired. Please log in again.',
    403 => "You don't have access to this.",
    404 => 'Not found.',
    429 => 'Too many attempts. Please wait a moment and try again.',
    final s? when s >= 500 => 'Something went wrong on our side. Try again.',
    _ => 'Something went wrong. Please try again.',
  };

  /// IANA zone for the `TZ` header. Dart only knows the offset, so this
  /// covers India (where the product runs); other offsets send nothing
  /// and the server uses its default.
  static String? _timeZone() =>
      DateTime.now().timeZoneOffset == const Duration(hours: 5, minutes: 30)
      ? 'Asia/Kolkata'
      : null;
}

/// The app's API client, made in `main()` over the saved cookie jar.
/// Null in widget tests, which then use the offline demo data.
final apiClientProvider = Provider<ApiClient?>((_) => null);
