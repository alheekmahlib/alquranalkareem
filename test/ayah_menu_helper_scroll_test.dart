import 'package:alquranalkareem/core/utils/constants/extensions/bottom_sheet_extension.dart';
import 'package:alquranalkareem/presentation/screens/quran_page/data/helper/ayah_menu_helper.dart';
import 'package:family_bottom_sheet/family_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// family_bottom_sheet 0.x كانت تركّب صفحة الورقة مرتين فيرتبط الـ controller
/// بموضعين؛ منذ 1.0 تُركَّب مرة واحدة. هذه الاختبارات تثبت ذلك وتضمن أن
/// التحريك التلقائي لكلمات الآية يعمل داخل الورقة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> openSheetWithWordsRow(
    WidgetTester tester,
    ScrollController controller,
  ) {
    Get.testMode = true;
    return tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                key: const Key('open-sheet'),
                onPressed: () => BottomSheetExtension(null).customBottomSheet(
                  SizedBox(
                    height: 50,
                    child: SingleChildScrollView(
                      controller: controller,
                      scrollDirection: Axis.horizontal,
                      child: const SizedBox(width: 1000, height: 50),
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'صفحة الورقة تُركَّب مرة واحدة فيرتبط الـ controller بموضع واحد',
    (tester) async {
      final controller = ScrollController();
      await openSheetWithWordsRow(tester, controller);

      await tester.tap(find.byKey(const Key('open-sheet')));
      await tester.pumpAndSettle();

      expect(controller.positions.length, 1);
      expect(controller.hasClients, isTrue);

      Get.back<void>();
      await tester.pumpAndSettle();
      controller.dispose();
    },
  );

  testWidgets('scrollToWord يحرّك كل المواضع دون AssertionError', (
    tester,
  ) async {
    final controller = ScrollController();
    await openSheetWithWordsRow(tester, controller);

    await tester.tap(find.byKey(const Key('open-sheet')));
    await tester.pumpAndSettle();

    final maxScroll = controller.positions.first.maxScrollExtent;
    expect(maxScroll, greaterThan(0));

    // قبل الإصلاح: قراءة .position هنا كانت ترمي
    // AssertionError (_positions.length == 1).
    AyahMenuHelper.scrollToWord(controller, wordNumber: 3, totalWords: 5);
    await tester.pumpAndSettle();

    final expected = maxScroll * 2 / 4;
    for (final position in controller.positions) {
      expect(position.pixels, closeTo(expected, 0.5));
    }

    // حارسا الحافة: لا مواضع (ورقة مغلقة) أو كلمة واحدة — بلا استثناءات.
    AyahMenuHelper.scrollToWord(controller, wordNumber: 0, totalWords: 0);
    AyahMenuHelper.scrollToWord(controller, wordNumber: 1, totalWords: 1);

    Get.back<void>();
    await tester.pumpAndSettle();
    controller.dispose();
  });

  testWidgets('isOpen يسقط حين تغطي صفحةٌ ورقةَ الآية ويعود بعودتها', (
    tester,
  ) async {
    Get.testMode = true;
    late BuildContext pageContext;
    await tester.pumpWidget(
      const GetMaterialApp(home: Scaffold(body: SizedBox.shrink())),
    );
    BottomSheetExtension(null).customBottomSheet(
      AyahSheetTracker(
        child: Builder(
          builder: (context) {
            pageContext = context;
            return const Text('options');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(AyahMenuHelper.isOpen, isTrue);

    BottomSheetExtension(
      null,
    ).customPushToPage(pageContext, const Text('tafsir'));
    await tester.pumpAndSettle();
    expect(find.text('tafsir'), findsOneWidget);
    expect(AyahMenuHelper.isOpen, isFalse);

    FamilyModalSheet.of(pageContext).popPage();
    await tester.pumpAndSettle();
    expect(AyahMenuHelper.isOpen, isTrue);

    AyahMenuHelper.close();
    await tester.pumpAndSettle();
    expect(AyahMenuHelper.isOpen, isFalse);
  });
}
