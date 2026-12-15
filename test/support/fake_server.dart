import 'dart:convert';
import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:dio/dio.dart';

typedef Reply = ({int status, Object? body, List<String> cookies});

Reply ok(Object? body, {List<String> cookies = const []}) =>
    (status: 200, body: body, cookies: cookies);
Reply reject(int status, Object? body) =>
    (status: status, body: body, cookies: const []);

/// Answers requests from [routes] ("POST /path") and records them.
class FakeServer implements HttpClientAdapter {
  FakeServer(this.routes);

  final Map<String, Reply Function(RequestOptions)> routes;
  final calls = <RequestOptions>[];

  List<String> get paths => [for (final c in calls) c.path];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    final route = routes['${options.method} ${options.path}'];
    final r = route == null
        ? reject(404, {'message': 'Not found'})
        : route(options);
    return ResponseBody.fromString(
      jsonEncode(r.body),
      r.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        'set-cookie': r.cookies,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const base = 'https://api.test';

ApiClient client(FakeServer server) =>
    ApiClient(baseUrl: base, jar: CookieJar(), adapter: server);

/// CSRF cookie route every fake server needs.
Reply csrf(RequestOptions _) => ok(null, cookies: ['XSRF-TOKEN=t; Path=/']);
