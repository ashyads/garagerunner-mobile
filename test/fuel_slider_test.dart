import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/garage/widgets/garage_widgets.dart';

void main() {
  testWidgets('Fuel level: the % box and the slider follow each other', (
    tester,
  ) async {
    int? fuel;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: StatefulBuilder(
              builder: (context, setState) => FuelSlider(
                value: fuel,
                onChanged: (v) => setState(() => fuel = v),
              ),
            ),
          ),
        ),
      ),
    );
    Slider slider() => tester.widget<Slider>(find.byType(Slider));
    TextField box() =>
        tester.widget<TextField>(find.byKey(const Key('fuel-percent')));

    // Typing a % moves the slider; over 100 is held at 100.
    await tester.enterText(find.byKey(const Key('fuel-percent')), '38');
    await tester.pump();
    expect(fuel, 38);
    expect(slider().value, 38);
    await tester.enterText(find.byKey(const Key('fuel-percent')), '140');
    await tester.pump();
    expect(fuel, 100);
    expect(box().controller!.text, '100');

    // Dragging the slider updates the box.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    final s = tester.getRect(find.byType(Slider));
    await tester.tapAt(Offset(s.left + 12 + (s.width - 24) * 0.7, s.center.dy));
    await tester.pump();
    expect(fuel, inInclusiveRange(68, 72));
    expect(box().controller!.text, '$fuel');

    // The marks set the steps.
    await tester.tap(find.text('Empty'));
    await tester.pump();
    expect(fuel, 0);
    expect(box().controller!.text, '0');
  });
}
