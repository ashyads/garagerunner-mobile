import 'package:garagerunner_mobile/core/permissions/device_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// permission_handler's channel; statuses: 0 denied, 1 granted,
/// 3 limited, 4 permanently denied.
const _channel = MethodChannel('flutter.baseflow.com/permissions/methods');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var status = 0;
  var requests = 0;

  setUp(() {
    status = 0;
    requests = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          switch (call.method) {
            case 'checkPermissionStatus':
              return status;
            case 'requestPermissions':
              requests++;
              status = 1;
              return {for (final p in call.arguments as List) p: 1};
            case 'openAppSettings':
              return true;
          }
          return null;
        });
  });

  Future<bool?> run(WidgetTester tester, DeviceAccess access) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await DevicePermission.ensure(context, access),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('asks once, then opens straight away', (tester) async {
    // First time: our sheet, then the system request.
    await run(tester, DeviceAccess.camera);
    expect(find.text('Allow camera access'), findsOneWidget);
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(requests, 1);

    // Granted now: no sheet, no request.
    final again = await run(tester, DeviceAccess.camera);
    expect(again, isTrue);
    expect(find.text('Allow camera access'), findsNothing);
    expect(requests, 1);
  });

  testWidgets('limited photo access counts as granted', (tester) async {
    status = 3;
    expect(await run(tester, DeviceAccess.photos), isTrue);
    expect(find.text('Allow photo access'), findsNothing);
  });

  testWidgets('blocked access points to Settings', (tester) async {
    status = 4;
    await run(tester, DeviceAccess.camera);
    expect(find.text('Camera access is off'), findsOneWidget);
    expect(find.text('Open Settings'), findsOneWidget);
    await tester.tap(find.text('Not Now'));
    await tester.pumpAndSettle();
    expect(requests, 0);
  });
}
