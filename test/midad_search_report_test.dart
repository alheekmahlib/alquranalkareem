import 'dart:io';

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'fixtures/midad/support.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
  @override
  Future<String?> getApplicationSupportPath() async => path;
}

Quotation _hadith(String text, String book) => Quotation(
  text: text,
  type: QuotationType.hadith,
  bookSourceName: book,
  sourceLabel: 'مكتبة الحكمة',
);

const _part1 = Quotation(
  text: 'أول التفسير',
  type: QuotationType.tafsir,
  toolName: 'fetch_tafsir',
  bookSourceName: 'تفسير السعدي',
  surah: 2,
  ayah: 255,
  sourceSlug: 'saadi',
  totalParts: 2,
);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final dir = await Directory.systemTemp.createTemp('midad_report_test');
    PathProviderPlatform.instance = _FakePathProvider(dir.path);
    await GetStorage.init();
  });
  setUp(() {
    Get.testMode = true;
    Get.clearTranslations();
    Get.addTranslations({'ar': midadLocale('ar')});
    Get.locale = const Locale('ar');
  });

  test('counts match the cards: parts of one text are one text', () {
    final part2 = Quotation.fromJson({..._part1.toJson(), 'pt': 2});
    final books = SearchReport.books([
      _part1,
      part2,
      _hadith('أ', 'كتاب صحيح البخاري'),
      _hadith('ب', 'صحيح البخاري'),
      const Quotation(text: 'ج', type: QuotationType.ayah, sourceLabel: 'مركز'),
    ]);
    expect(books, {'تفسير السعدي': 1, 'صحيح البخاري': 2, 'مركز': 1});
  });

  test('a saved conversation reopens with its report and parts', () {
    const report = SearchReport(
      searched: {MidadSection.fiqh},
      unavailable: {MidadSection.quran},
      isRuling: true,
      notice: SearchNotice.onDevice,
    );
    final message = ChatMessage(
      role: ChatRole.assistant,
      content: report.toText(const [_part1]),
      quotations: const [_part1],
      report: report,
      isHelpful: false,
    );
    final restored = ChatMessage.fromJson(message.toJson());
    expect(restored.report!.toJson(), report.toJson());
    expect(restored.quotations.single.toJson(), _part1.toJson());
    expect(restored.quotations.single.hasNextPart, isTrue);
    expect(message.content, contains('وليست فتوى'));
    expect(message.content, contains('midadReportOnDevice'.tr));
    expect(restored.isHelpful, isFalse);
    expect(restored.withQuotations(const []).isHelpful, isFalse);
  });

  test('conversations saved before the report still open', () {
    final old = ChatMessage.fromJson(const {
      'r': 'assistant',
      'c': 'مقدمة قديمة',
      'qs': [
        {'tx': 'نص', 'tp': 'typeFromTheFuture'},
      ],
    });
    expect(old.report, isNull);
    expect(old.content, 'مقدمة قديمة');
    expect(old.quotations.single.type, QuotationType.other);
    expect(old.quotations.single.hasNextPart, isFalse);
  });

  test('every language has the report texts', () {
    const keys = [
      'midadReportSearched',
      'midadReportUnavailable',
      'midadReportNothing',
      'midadReportCount',
      'midadReportNotFatwa',
      'midadNextPart',
      'midadPartOf',
      'midadProvidedBy',
      'midadSearchingIn',
      'slowAnswerNotice',
      'midadSearchModelError',
      'midadAyahOutOfRange',
      'midadDeviceBooks',
      'midadFeedbackQuestion',
      'midadFeedbackYes',
      'midadFeedbackNo',
      'midadFeedbackSent',
      'midadFeedbackFailed',
      'midadFeedbackDialogTitle',
      'midadFeedbackDialogBody',
      'midadFeedbackSendQuestion',
      'midadFeedbackRatingOnly',
      'midadSearchIntro',
      'midadGoToAyah',
      'showMore',
      'showFullText',
      'midadSourcesTitle',
      'midadSourcesIntro',
      'midadSourcesModel',
      'midadSourcesHadith',
      'midadSourcesBooks',
    ];
    for (final file in Directory('assets/locales').listSync()) {
      final code = file.uri.pathSegments.last.replaceAll('.json', '');
      final texts = midadLocale(code);
      for (final key in [
        ...keys,
        for (final section in MidadSection.values) section.labelKey,
        for (final type in QuotationType.values) type.labelKey,
        for (final failure in LlmFailure.values) failure.messageKey,
        for (final notice in SearchNotice.values) notice.labelKey,
      ]) {
        expect(texts[key], isNotEmpty, reason: '$code: $key');
      }
    }
  });

  testWidgets('a rating is kept only if it was sent', (tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    for (final (reply, expected) in [
      (const MidadAnswer(), true),
      (const LlmException(LlmFailure.unreachable), null),
    ]) {
      final llm = FakeLlm(reply);
      final ctrl = AiSearchController(llm: llm);
      const message = ChatMessage(
        role: ChatRole.assistant,
        content: '',
        quotations: [_part1],
        report: SearchReport(searched: {MidadSection.tafsir}),
      );
      ctrl.state.assistantMessages.add(message);
      await tester.runAsync(() => ctrl.rateAnswer(message, isHelpful: true));
      expect(ctrl.state.assistantMessages.single.isHelpful, expected);
      final (isHelpful, tools, question) = llm.ratings.single;
      expect((isHelpful, question), (true, null));
      expect(tools, ['fetch_tafsir']);
      ctrl.state.searchTextEditing.dispose();
    }
  });

  testWidgets('tapping a book scrolls to its first text', (tester) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final message = ChatMessage(
      role: ChatRole.assistant,
      content: '',
      report: const SearchReport(
        searched: {MidadSection.hadith, MidadSection.fiqh},
        unavailable: {MidadSection.quran},
        isRuling: true,
      ),
      quotations: [
        _hadith('نص طويل ' * 400, 'صحيح البخاري'),
        _hadith('نص المغني', 'المغني'),
      ],
    );
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: ListView(children: [MessageBubble(message: message)]),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('بُحث في: الحديث، الفقه'), findsOneWidget);
    expect(find.text('تعذّر الوصول إلى: القرآن الكريم'), findsOneWidget);
    expect(find.text('midadReportNotFatwa'.tr), findsOneWidget);

    final target = find.textContaining('نص المغني');
    expect(tester.getTopLeft(target).dy, greaterThan(700));
    await tester.tap(find.text('المغني').first);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(target).dy, lessThan(700));

    await tester.pumpWidget(const SizedBox.shrink());
    Get.reset();
    await tester.pump();
  });

  testWidgets('the next part button goes away once the part is shown', (
    tester,
  ) async {
    Future<void> show(List<Quotation> quotations) => tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MessageBubble(
              message: ChatMessage(
                role: ChatRole.assistant,
                content: '',
                quotations: quotations,
                report: const SearchReport(searched: {MidadSection.tafsir}),
              ),
            ),
          ),
        ),
      ),
    );
    final label = 'midadNextPart'.trParams({'part': '2', 'total': '2'});
    await show([_part1]);
    expect(find.text(label), findsOneWidget);
    await show([
      _part1,
      Quotation.fromJson({..._part1.toJson(), 'pt': 2}),
    ]);
    expect(find.text(label), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    Get.reset();
    await tester.pump();
  });
}
