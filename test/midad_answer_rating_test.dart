import 'dart:io';

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'fixtures/midad/support.dart';

const _message = ChatMessage(
  role: ChatRole.assistant,
  content: '',
  report: SearchReport(searched: {MidadSection.fiqh}),
);

/// يسجّل التقييمات بدل إرسالها.
class _FakeController extends GetxController implements AiSearchController {
  final ratings = <(bool, String?)>[];

  @override
  Future<void> rateAnswer(
    ChatMessage message, {
    required bool isHelpful,
    String? question,
  }) async => ratings.add((isHelpful, question));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeController ctrl;

  setUp(() {
    Get.testMode = true;
    Get.clearTranslations();
    Get.addTranslations({'ar': midadLocale('ar')});
    Get.locale = const Locale('ar');
    ctrl = _FakeController();
    Get.put<AiSearchController>(ctrl);
  });
  tearDown(Get.reset);

  Future<void> show(WidgetTester tester, ChatMessage message) =>
      tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            // أضيق عرض شائع مع مكان زرّي النسخ والمشاركة.
            body: SizedBox(
              width: 220,
              child: AnswerRating(message: message, question: 'سؤالي'),
            ),
          ),
        ),
      );

  Future<void> tapNotHelpful(WidgetTester tester) async {
    await tester.tap(find.byTooltip('midadFeedbackNo'.tr));
    await tester.pumpAndSettle();
    expect(find.text('سؤالي'), findsOneWidget);
  }

  testWidgets('a good rating is sent without the question', (tester) async {
    await show(tester, _message);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('midadFeedbackYes'.tr));
    await tester.pumpAndSettle();
    expect(ctrl.ratings, [(true, null)]);
  });

  testWidgets('the question is sent only after it is agreed to', (
    tester,
  ) async {
    await show(tester, _message);
    await tapNotHelpful(tester);
    expect(ctrl.ratings, isEmpty);
    await tester.tap(find.text('midadFeedbackSendQuestion'.tr));
    await tester.pumpAndSettle();
    await tapNotHelpful(tester);
    await tester.tap(find.text('midadFeedbackRatingOnly'.tr));
    await tester.pumpAndSettle();
    expect(ctrl.ratings, [(false, 'سؤالي'), (false, null)]);
  });

  testWidgets('the dialog fits a small screen in every language', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final file in Directory('assets/locales').listSync()) {
      final language = file.uri.pathSegments.last.replaceAll('.json', '');
      Get.addTranslations({language: midadLocale(language)});
      Get.locale = Locale(language);
      await show(tester, _message);
      await tapNotHelpful(tester);
      expect(tester.takeException(), isNull, reason: language);
      Get.back<void>();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('closing the dialog sends nothing', (tester) async {
    await show(tester, _message);
    await tapNotHelpful(tester);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('سؤالي'), findsNothing);
    expect(ctrl.ratings, isEmpty);
  });

  testWidgets('an answer is rated once', (tester) async {
    await show(tester, _message.withRating(true));
    expect(find.text('midadFeedbackQuestion'.tr), findsNothing);
    await tester.tap(find.byTooltip('midadFeedbackNo'.tr));
    await tester.pumpAndSettle();
    expect(ctrl.ratings, isEmpty);
  });
}
