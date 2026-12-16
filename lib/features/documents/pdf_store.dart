import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// The phone's own PDF tools (`crew/pdf` in `PdfChannel.kt`): page count,
/// pages as images, print, save a copy, share.
class PdfTools {
  const PdfTools([this._channel = const MethodChannel('crew/pdf')]);

  final MethodChannel _channel;

  Future<int> pageCount(String path) async =>
      await _channel.invokeMethod<int>('pageCount', {'path': path}) ?? 0;

  Future<Uint8List> renderPage(String path, int index, int width) async =>
      await _channel.invokeMethod<Uint8List>('renderPage', {
        'path': path,
        'index': index,
        'width': width,
      }) ??
      Uint8List(0);

  Future<void> print(String path, String name) =>
      _channel.invokeMethod<void>('print', {'path': path, 'name': name});

  /// True once the copy is written; false when the picker was closed.
  Future<bool> save(String path, String name) async =>
      await _channel.invokeMethod<bool>('save', {'path': path, 'name': name}) ??
      false;

  Future<void> share(String path, String name) =>
      _channel.invokeMethod<void>('share', {'path': path, 'name': name});

  /// The system file picker for a CSV: its name and text, null if cancelled.
  Future<({String name, String text})?> openText() async {
    final r = await _channel.invokeMapMethod<String, Object?>('openText');
    if (r == null) return null;
    return (name: '${r['name'] ?? ''}', text: '${r['text'] ?? ''}');
  }

  /// Opens [url] in its app (a WhatsApp `wa.me` link); false when the phone
  /// can't open it, or the app was built before this was added.
  Future<bool> openLink(String url) async {
    try {
      return await _channel.invokeMethod<bool>('openLink', {'url': url}) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

final pdfToolsProvider = Provider<PdfTools>((_) => const PdfTools());

/// Fetches a public document link as bytes.
typedef PdfDownloader = Future<List<int>> Function(String url);

final pdfDownloaderProvider = Provider<PdfDownloader>(
  (_) => httpPdfDownloader(),
);

/// Downloads over the internet (the default [pdfDownloaderProvider]).
PdfDownloader httpPdfDownloader() {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 60),
    ),
  );
  return (url) async {
    final res = await dio.get<List<int>>(
      url,
      options: Options(responseType: ResponseType.bytes),
    );
    return res.data ?? const [];
  };
}

/// Where PDFs are kept while open (the provider in `PdfChannel.kt` only
/// serves this folder).
final pdfFolderProvider = Provider<Future<Directory>>((_) async {
  final dir = Directory('${(await getTemporaryDirectory()).path}/pdf');
  return dir.create(recursive: true);
});

/// One PDF to show: its public link and the name it's saved or shared as.
typedef PdfSource = ({String url, String name});

class PdfViewState {
  const PdfViewState({
    this.loading = true,
    this.error,
    this.path,
    this.pages = 0,
    this.busy,
  });

  final bool loading;
  final String? error;

  /// The downloaded file.
  final String? path;
  final int pages;

  /// "print", "save" or "share" while that's running.
  final String? busy;

  bool get ready => path != null && pages > 0;

  PdfViewState copyWith({String? Function()? busy}) => PdfViewState(
    loading: loading,
    error: error,
    path: path,
    pages: pages,
    busy: busy == null ? this.busy : busy(),
  );
}

/// Downloads the PDF into the app, then counts its pages.
class PdfViewStore extends Notifier<PdfViewState> {
  PdfViewStore(this.source);

  final PdfSource source;

  @override
  PdfViewState build() {
    Future.microtask(load);
    return const PdfViewState();
  }

  /// A file name made from [PdfSource.name]: letters, digits, - and _.
  String get fileName {
    final safe = source.name
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    return '${safe.isEmpty ? 'document' : safe}.pdf';
  }

  Future<void>? _loading;

  /// Downloads the PDF; a call while one is running waits for that one.
  Future<void> load() =>
      _loading ??= _load().whenComplete(() => _loading = null);

  Future<void> _load() async {
    if (source.url.trim().isEmpty) {
      state = const PdfViewState(
        loading: false,
        error: 'The document is not ready yet. Please try again shortly.',
      );
      return;
    }
    state = const PdfViewState();
    try {
      final download = ref.read(pdfDownloaderProvider);
      final folder = ref.read(pdfFolderProvider);
      final tools = ref.read(pdfToolsProvider);
      final bytes = await download(source.url.trim());
      if (!ref.mounted) return;
      if (bytes.length < 5 || String.fromCharCodes(bytes.take(4)) != '%PDF') {
        throw const FormatException();
      }
      final dir = await folder;
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);
      final pages = await tools.pageCount(file.path);
      if (!ref.mounted) return;
      state = PdfViewState(loading: false, path: file.path, pages: pages);
    } on MissingPluginException {
      _fail('Viewing PDFs is not supported on this device yet.');
    } on DioException {
      _fail('Could not download the document. Check the connection.');
    } on FormatException {
      _fail('The document could not be read.');
    } on PlatformException catch (e) {
      _fail(e.message ?? 'The document could not be read.');
    } on FileSystemException {
      _fail('Could not keep the document on this phone.');
    }
  }

  void _fail(String m) {
    if (ref.mounted) state = PdfViewState(loading: false, error: m);
  }

  /// Runs one of the phone's tools on the file. Returns an error, or null.
  Future<String?> _run(
    String what,
    Future<void> Function(PdfTools t, String path) go,
  ) async {
    final path = state.path;
    if (path == null || state.busy != null) return null;
    state = state.copyWith(busy: () => what);
    try {
      await go(ref.read(pdfToolsProvider), path);
      return null;
    } on MissingPluginException {
      return 'This is not supported on this device yet.';
    } on PlatformException catch (e) {
      return e.message ?? 'Something went wrong. Please try again.';
    } finally {
      if (ref.mounted) state = state.copyWith(busy: () => null);
    }
  }

  Future<String?> print() => _run('print', (t, p) => t.print(p, source.name));

  Future<String?> share() => _run('share', (t, p) => t.share(p, source.name));

  /// Saves a copy where the user picks. Returns an error, or null.
  Future<String?> save() => _run('save', (t, p) => t.save(p, fileName));
}

final pdfViewStore = NotifierProvider.autoDispose
    .family<PdfViewStore, PdfViewState, PdfSource>(PdfViewStore.new);

/// Page [index] of the PDF at [path], [width] px wide.
final pdfPageProvider = FutureProvider.autoDispose
    .family<Uint8List, ({String path, int index, int width})>(
      (ref, p) =>
          ref.read(pdfToolsProvider).renderPage(p.path, p.index, p.width),
    );
