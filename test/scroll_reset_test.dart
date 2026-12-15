import 'package:garagerunner_mobile/features/shell/app_shell.dart'
    show scrollToTop;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('scrollToTop resets lists to where they open', (tester) async {
    final plain = ScrollController();
    final timeline = ScrollController(initialScrollOffset: 300);
    final side = ScrollController();
    late BuildContext root;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            root = context;
            return Column(
              children: [
                SizedBox(
                  height: 60,
                  child: ListView(
                    controller: side,
                    scrollDirection: Axis.horizontal,
                    children: [for (var i = 0; i < 40; i++) Text('chip $i')],
                  ),
                ),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: ListView(
                          controller: plain,
                          children: [
                            for (var i = 0; i < 100; i++) Text('row $i'),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          controller: timeline,
                          children: [
                            for (var i = 0; i < 100; i++) Text('hour $i'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
    plain.jumpTo(800);
    timeline.jumpTo(900);
    side.jumpTo(200);
    await tester.pump();

    scrollToTop(root);
    await tester.pump();

    expect(plain.offset, 0);
    expect(timeline.offset, 300); // its own opening offset
    expect(side.offset, 200); // sideways strips are left alone
  });
}
