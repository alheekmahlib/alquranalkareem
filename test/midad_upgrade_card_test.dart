import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'fixtures/midad/device.dart';

void main() {
  final hadith = FakeDevice.section('hadith');

  setUpAll(initMidadStorage);

  Future<AiSearchController> pump(
    WidgetTester tester, {
    bool canSkip = true,
  }) async {
    final device = FakeDevice();
    addTearDown(device.dispose);
    final ctrl = AiSearchController(device: device.search);
    ctrl.state.outdatedSections.value = [hadith];
    ctrl.state.oldBytes.value = 133000000;
    // أضيق هاتف مع خط مكبّر.
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: UpgradeCard(ctrl: ctrl, canSkip: canSkip),
            ),
          ),
        ),
      ),
    );
    // مؤقّت المتحكم العام الذي يقرأ منه تحويل الأرقام.
    await tester.pump(const Duration(seconds: 1));
    return ctrl;
  }

  testWidgets('the card offers upgrading or skipping', (tester) async {
    await pump(tester);
    expect(find.text('midadUpgradeAction'), findsOneWidget);
    expect(find.text('skip'), findsOneWidget);
    expect(find.text('cancel'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the menu card has no skip button', (tester) async {
    await pump(tester, canSkip: false);
    expect(find.text('midadUpgradeAction'), findsOneWidget);
    expect(find.text('skip'), findsNothing);
  });

  testWidgets('a running upgrade shows its progress and stops', (tester) async {
    final ctrl = await pump(tester);
    ctrl.state.isUpgrading.value = true;
    ctrl.state.isSharedDownloading.value = true;
    ctrl.state.sharedProgress.value = 0.5;
    await tester.pump();
    expect(find.textContaining('40.9 / 82 MB'), findsOneWidget);
    expect(find.text('cancel'), findsOneWidget);
    expect(find.text('skip'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a section that still works does not look disabled', (
    tester,
  ) async {
    final device = FakeDevice();
    addTearDown(device.dispose);
    final ctrl = Get.put(AiSearchController(device: device.search));
    addTearDown(Get.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SectionDownloadCard(section: hadith, onDownload: () {}),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    double opacity() => tester
        .widget<Opacity>(
          find
              .descendant(
                of: find.byType(SectionDownloadCard),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;

    expect(opacity(), lessThan(1), reason: 'needs the search model first');
    ctrl.state.setSectionLoaded('hadith', true);
    await tester.pump();
    expect(opacity(), 1);
  });
}
