import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stormbound_client/presentation/ui/common.dart';

void main() {
  testWidgets('the match length picker fits a narrow phone and reports the choice', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var chosen = 12;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: StatefulBuilder(
              builder: (context, setState) => RoundsPicker(value: chosen, onChanged: (r) => setState(() => chosen = r)),
            ),
          ),
        ),
      ),
    );
    expect(find.textContaining('Standard: about'), findsOneWidget);
    await tester.tap(find.text('20'));
    await tester.pump();
    expect(chosen, 20);
    expect(find.textContaining('Epic: about 56 min'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
