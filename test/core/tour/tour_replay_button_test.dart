import 'package:alquranalkareem/core/tour/tour_replay_button.dart';
import 'package:alquranalkareem/core/widgets/custom_button.dart';
import 'package:flexible_sheet/flexible_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pumpButton(
  WidgetTester tester, {
  FlexibleSheetController? barController,
}) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: Stack(
        children: [
          TourReplayButton(onPressed: () {}, barController: barController),
        ],
      ),
    ),
  ),
);

void main() {
  testWidgets('hides and shows along with the bar', (tester) async {
    final controller = FlexibleSheetController();
    addTearDown(controller.dispose);
    await _pumpButton(tester, barController: controller);
    expect(find.byType(CustomButton), findsOneWidget);

    controller.hideHandle();
    await tester.pump();
    expect(find.byType(CustomButton), findsNothing);

    controller.showHandle();
    await tester.pump();
    expect(find.byType(CustomButton), findsOneWidget);
  });

  testWidgets('starts hidden when the bar is already hidden', (tester) async {
    final controller = FlexibleSheetController()..hideHandle();
    addTearDown(controller.dispose);
    await _pumpButton(tester, barController: controller);
    expect(find.byType(CustomButton), findsNothing);
  });

  testWidgets('stays visible without a bar controller', (tester) async {
    await _pumpButton(tester);
    expect(find.byType(CustomButton), findsOneWidget);
  });
}
