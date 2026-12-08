import 'dart:io';

import 'package:crew_mobile/core/theme/app_theme.dart';
import 'package:crew_mobile/features/documents/pdf_store.dart';
import 'package:crew_mobile/features/documents/pdf_viewer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 1×1 white PNG, as `renderPage` returns.
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xFF, 0xFF, 0xFF,
  0x7F, 0x00, 0x09, 0xFB, 0x03, 0xFD, 0x05, 0x43, 0x45, 0xCA, 0x00, 0x00,
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

const _channel = MethodChannel('crew/pdf');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late List<MethodCall> calls;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('pdf-test');
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'pageCount' => 2,
            'renderPage' => _png,
            'save' => true,
            _ => null,
          };
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    dir.deleteSync(recursive: true);
  });

  ProviderContainer containerFor(List<int> Function(String url) download) {
    final c = ProviderContainer(
      overrides: [
        pdfDownloaderProvider.overrideWithValue((url) async => download(url)),
        pdfFolderProvider.overrideWithValue(Future.value(dir)),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  final pdfBytes = '%PDF-1.4 test'.codeUnits;
  const source = (
    url: 'https://files.test/inv-70.pdf',
    name: 'Invoice #INV-70',
  );

  test('a PDF downloads into the app and counts its pages', () async {
    final c = containerFor((_) => pdfBytes);
    final provider = pdfViewStore(source);
    final sub = c.listen(provider, (_, _) {});
    addTearDown(sub.close);
    await c.read(provider.notifier).load();
    final s = c.read(provider);
    expect(s.error, isNull);
    expect(s.pages, 2);
    expect(s.path, endsWith('Invoice-INV-70.pdf'));
    expect(File(s.path!).readAsBytesSync(), pdfBytes);

    // Print, save and share act on the downloaded file.
    expect(await c.read(provider.notifier).print(), isNull);
    expect(await c.read(provider.notifier).save(), isNull);
    expect(await c.read(provider.notifier).share(), isNull);
    expect(
      [for (final x in calls) x.method],
      ['pageCount', 'print', 'save', 'share'],
    );
    expect(calls[1].arguments, {'path': s.path, 'name': 'Invoice #INV-70'});
    expect(calls[2].arguments, {'path': s.path, 'name': 'Invoice-INV-70.pdf'});
  });

  test('not a PDF, or no link yet, says so', () async {
    final c = containerFor((_) => '<html>'.codeUnits);
    final provider = pdfViewStore(source);
    final sub = c.listen(provider, (_, _) {});
    addTearDown(sub.close);
    await c.read(provider.notifier).load();
    expect(c.read(provider).error, contains('could not be read'));

    const empty = (url: '', name: 'Receipt');
    final p2 = pdfViewStore(empty);
    final sub2 = c.listen(p2, (_, _) {});
    addTearDown(sub2.close);
    await c.read(p2.notifier).load();
    expect(c.read(p2).error, contains('not ready yet'));
  });

  testWidgets('the viewer shows pages with the actions above the nav bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    tester.view.padding = const FakeViewPadding(bottom: 48 * 2.8);
    tester.view.viewPadding = const FakeViewPadding(bottom: 48 * 2.8);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pdfDownloaderProvider.overrideWithValue((_) async => pdfBytes),
          pdfFolderProvider.overrideWithValue(Future.value(dir)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () =>
                      openPdf(context, source.url, title: source.name),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('Print').evaluate().isNotEmpty) break;
    }
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.text('Invoice #INV-70'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Save Copy'), findsOneWidget);
    expect(find.byType(Image), findsWidgets);
    const navTop = 2412 / 2.8 - 48;
    expect(
      tester.getRect(find.text('Print')).bottom,
      lessThanOrEqualTo(navTop),
    );
    // Share sits in the header; Save Copy and Print share the bottom bar.
    expect(tester.getRect(find.text('Share')).top, lessThan(120));
    final save = find.text('Save Copy');
    expect(
      tester.getCenter(save).dx,
      lessThan(tester.getCenter(find.text('Print')).dx),
    );
    // Room for the whole label: "Save Copy" needs about 70px in the
    // app's font (the test font draws every letter as a wide block, so
    // the label is measured by the space it gets, not by overflow).
    expect(tester.getSize(save).width, greaterThan(100));

    await tester.tap(find.text('Print'));
    await tester.pump();
    expect(calls.map((c) => c.method), contains('print'));
  });
}
