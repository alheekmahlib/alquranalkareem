import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:floating_menu_expendable/floating.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:network_kit/network_kit.dart';

import 'fixtures/midad/device.dart';
import 'fixtures/midad/support.dart';

SearchResult result(String section, double score, {String text = 'نص'}) =>
    SearchResult(
      score: score,
      sectionId: section,
      metadata: SearchMetadata.ofPassage(
        sectionId: section,
        id: 1,
        text: text,
        book: 'صحيح البخاري',
        author: 'البخاري',
        title: 'باب النية',
        reference: 'كتاب بدء الوحي، حديث رقم 1',
        origin: 'موقع sunnah.com',
      ),
    );

void main() {
  final hadith = FakeDevice.section('hadith');
  final fiqh = FakeDevice.section('fiqh');
  final seerah = FakeDevice.section('seerah');

  setUpAll(initMidadStorage);
  setUp(() => SearchSection.all = [hadith, fiqh, seerah]);

  group('sections are ordered by their nearest text', () {
    test('whatever its place among the results of the section', () {
      final state = AiSearchState()
        ..setSectionResults('hadith', [result('hadith', 0.6)])
        ..setSectionResults('fiqh', [result('fiqh', 0.5), result('fiqh', 0.7)]);
      expect(state.foundSections, [fiqh, hadith]);
    });

    test('and equal ones keep their usual order', () {
      final state = AiSearchState()
        ..setSectionResults('seerah', [result('seerah', 0.6)])
        ..setSectionResults('hadith', [result('hadith', 0.6)]);
      expect(state.foundSections, [hadith, seerah]);
    });

    test('and their cards appear in that order', () {
      final state = AiSearchState()
        ..setSectionResults('hadith', [result('hadith', 0.6)])
        ..setSectionResults('fiqh', [result('fiqh', 0.7)])
        ..startStreaming();
      expect(state.nextStreamingKey.value, 'fiqh_0');
      state.markCardCompleted('fiqh_0');
      expect(state.nextStreamingKey.value, 'hadith_0');
    });
  });

  group('a passage says where it comes from', () {
    SearchMetadata of(String section, String book, String? title, String at) =>
        SearchMetadata.ofPassage(
          sectionId: section,
          id: 1,
          text: 'نص',
          book: book,
          author: 'المؤلف',
          title: title,
          reference: at,
        );

    test('a book page', () {
      final page = of('fiqh', 'كتاب المغني', 'باب المياه', '305');
      expect(page.citation, 'كتاب المغني — المؤلف — باب المياه — ص 305');
      expect(page.details['page_number'], 305);
    });

    test('a hadith', () {
      final hadith = of('hadith', 'صحيح مسلم', null, 'حديث رقم 1080');
      expect(hadith.citation, 'صحيح مسلم — المؤلف — حديث رقم 1080');
      expect(hadith.details['page_number'], isNull);
    });

    test('the author is left out when the title already names him', () {
      String citation(String book, String author) => SearchMetadata.ofPassage(
        sectionId: 'hadith',
        id: 1,
        text: 'نص',
        book: book,
        author: author,
        reference: 'حديث رقم 1',
      ).citation;
      expect(citation('سنن ابن ماجه', 'ابن ماجه'), 'سنن ابن ماجه — حديث رقم 1');
      expect(
        citation('سنن أبي داود', 'أبو داود'),
        'سنن أبي داود — أبو داود — حديث رقم 1',
      );
    });

    test('a tafsir of one ayah or more', () {
      final tafsir = of(
        'quran_tafsir',
        'تفسير السعدي',
        'سورة النمل ‹ الآيات 17–19',
        '27:17-19',
      );
      expect(
        tafsir.citation,
        'تفسير السعدي — المؤلف — سورة النمل ‹ الآيات 17–19',
      );
      expect((tafsir.details['surah'], tafsir.details['ayah']), (27, 17));
      expect(tafsir.type, 'quran_tafsir');
    });

    test('an ayah', () {
      final ayah = SearchMetadata.ofPassage(
        sectionId: 'quran_tafsir',
        id: 1,
        text: 'نص',
        book: 'القرآن الكريم',
        author: '',
        title: 'سورة النمل ‹ الآية 18',
        reference: '27:18',
      );
      expect(ayah.type, 'quran');
      expect(ayah.citation, 'القرآن الكريم — سورة النمل ‹ الآية 18');
      final quotation = QuotationExtractor.fromDevice(
        SearchResult(score: 1, metadata: ayah, sectionId: 'quran_tafsir'),
      );
      expect(quotation.type, QuotationType.ayah);
      expect((quotation.surah, quotation.ayah), (27, 18));
      expect(quotation.attribution, ayah.citation);
    });

    test('the previous version already names its book', () {
      final old = SearchMetadata(
        id: 1,
        preview: 'نص',
        source: 'كتاب تفسير ابن كثير',
        author: 'ابن كثير',
        type: 'tafsir',
        reference: 'كتاب تفسير ابن كثير — ص 1349',
        details: {'book_number': 27, 'page_number': 1349},
      );
      expect(old.citation, 'كتاب تفسير ابن كثير — ص 1349');
    });

    test('the source of a hadith text is credited in the assistant too', () {
      expect(
        QuotationExtractor.fromDevice(result('hadith', 1)).sourceLabel,
        'موقع sunnah.com',
      );
    });
  });

  test('the assistant works offline once a section is on the device', () {
    final state = AiSearchState();
    expect(state.canAsk(isOnline: true), isTrue);
    expect(state.canAsk(isOnline: false), isFalse);
    state.setSectionLoaded('fiqh', true);
    expect(state.canAsk(isOnline: false), isTrue);
  });

  group('searching', () {
    late FakeDevice device;
    late AiSearchController ctrl;

    setUp(() async {
      device = FakeDevice()
        ..old.model = true
        ..old.sections.addAll(['hadith', 'fiqh']);
      ctrl = AiSearchController(device: device.search);
      await ctrl.ensureInitialized();
      ctrl.state.enabledSections.assignAll(['fiqh']);
    });
    tearDown(() => device.dispose());

    test('remembers which sections were searched', () async {
      await ctrl.search('سؤال');
      expect(ctrl.state.searchedSections, [fiqh]);
      expect(ctrl.state.foundSections, [fiqh]);
      ctrl.state.clearResults();
      expect(ctrl.state.searchedSections, isEmpty);
    });
  });

  group('the results page', () {
    late AiSearchController ctrl;

    Future<void> open(WidgetTester tester) async {
      final device = FakeDevice();
      addTearDown(device.dispose);
      ctrl = Get.put(AiSearchController(device: device.search));
      // تسأل البطاقة المكتبة عن كتابها، والمكتبة تتابع التنزيلات.
      Get.put(DownloadService());
      addTearDown(Get.reset);
      tester.view.physicalSize = const Size(400, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Future<void> show(WidgetTester tester, Widget child) async {
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('ar'),
          translations: _Arabic(),
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('a card names its book, place and text source', (tester) async {
      await open(tester);
      ctrl.state.completedCards.add('hadith_0');
      final found = result('hadith', 1);
      await show(tester, SearchResultCard(result: found, cardKey: 'hadith_0'));
      expect(find.text(found.metadata.citation), findsOneWidget);
      expect(find.text('عبر موقع sunnah.com'), findsOneWidget);
      expect(find.text('عرض النص الكامل'), findsNothing);
    });

    testWidgets('the words of the question are marked, and no others', (
      tester,
    ) async {
      await open(tester);
      ctrl.state.completedCards.add('hadith_0');
      final found = result(
        'hadith',
        1,
        text:
            'سُئِلَ عَنْ صِيَامِ يَوْمِ عَرَفَةَ ، وما قال فيه أحدهما في ما مضى',
      );
      await show(
        tester,
        SearchResultCard(
          result: found,
          cardKey: 'hadith_0',
          query: 'ما حكم الصيام في عرفة؟',
        ),
      );
      final marked = <String>[];
      final whole = StringBuffer();
      for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
        if (!text.text.toPlainText().startsWith('سُئِلَ')) continue;
        text.text.visitChildren((span) {
          if (span is! TextSpan || span.text == null) return true;
          whole.write(span.text);
          if (span.style?.fontWeight == FontWeight.bold) marked.add(span.text!);
          return true;
        });
      }
      expect(marked, ['صِيَامِ', 'عَرَفَةَ']);
      expect('$whole', found.metadata.preview);
    });

    testWidgets('a long text can be read to its end', (tester) async {
      await open(tester);
      ctrl.state.completedCards.add('hadith_0');
      final found = result('hadith', 1, text: 'كلمة من نص طويل ' * 100);
      await show(tester, SearchResultCard(result: found, cardKey: 'hadith_0'));
      final before = tester.getSize(find.byType(SearchResultCard)).height;
      await tester.tap(find.text('عرض النص الكامل'));
      await tester.pumpAndSettle();
      final after = tester.getSize(find.byType(SearchResultCard)).height;
      expect(after, greaterThan(before * 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('what is around a text is shown on demand', (tester) async {
      await open(tester);
      ctrl.state.completedCards.add('fiqh_0');
      SearchResult passage({String? before, String? after}) => SearchResult(
        score: 1,
        sectionId: 'fiqh',
        metadata: SearchMetadata.ofPassage(
          sectionId: 'fiqh',
          id: 5,
          text: 'النص نفسه ' * 60,
          book: 'المغني',
          author: 'ابن قدامة',
          reference: '12',
          before: before,
          after: after,
        ),
      );
      Finder text(String start) => find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().startsWith(start),
      );
      await show(
        tester,
        SearchResultCard(
          result: passage(before: 'ما قبله', after: 'ما بعده'),
          cardKey: 'fiqh_0',
        ),
      );
      expect(text('ما قبله'), findsNothing);
      await tester.tap(find.text('عرض ما قبله وما بعده'));
      await tester.pumpAndSettle();
      double top(String start) => tester.getTopLeft(text(start)).dy;
      expect(top('ما قبله'), lessThan(top('النص نفسه')));
      expect(top('النص نفسه'), lessThan(top('ما بعده')));
      // لا يُقطع النص بين ما قبله وما بعده.
      expect(find.text('عرض النص الكامل'), findsNothing);
      await tester.tap(find.text('إخفاء ما قبله وما بعده'));
      await tester.pumpAndSettle();
      expect(text('ما قبله'), findsNothing);

      await show(
        tester,
        SearchResultCard(result: passage(), cardKey: 'fiqh_0'),
      );
      expect(find.text('عرض ما قبله وما بعده'), findsNothing);
    });

    testWidgets('the downloads panel stays open while the page changes', (
      tester,
    ) async {
      await open(tester);
      Future<void> page() async {
        await tester.pumpWidget(
          GetMaterialApp(
            locale: const Locale('ar'),
            translations: _Arabic(),
            home: Scaffold(body: FloatingMenuWidget(ctrl: ctrl)),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
      }

      bool isOpen() => tester
          .widget<FloatingMenuExpendable>(find.byType(FloatingMenuExpendable))
          .controller
          .isOpen;

      await page();
      tester
          .widget<FloatingMenuExpendable>(find.byType(FloatingMenuExpendable))
          .controller
          .open();
      await tester.pump(const Duration(seconds: 1));
      expect(isOpen(), isTrue);
      await page();
      expect(isOpen(), isTrue);
    });

    testWidgets('the nearest section comes first', (tester) async {
      await open(tester);
      ctrl.isInitialized.value = true;
      ctrl.state
        ..currentQuery.value = 'سؤال'
        ..searchedSections.assignAll([hadith, fiqh, seerah])
        ..setSectionLoaded('hadith', true)
        ..setSectionResults('hadith', [result('hadith', 0.6)])
        ..setSectionResults('fiqh', [result('fiqh', 0.7)])
        ..introStreamed.value = true
        ..completedCards.addAll(['fiqh_0', 'hadith_0']);
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('ar'),
          translations: _Arabic(),
          home: Scaffold(body: SearchResultsList(ctrl: ctrl)),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('بُحث في: الحديث، الفقه، السيرة والتاريخ'), greaterThan(0));
      expect(top('من الفقه'), lessThan(top('من الحديث')));
      expect(find.text('من السيرة والتاريخ'), findsNothing);
    });

    testWidgets(
      'the results appear once the intro is done, and more on demand',
      (tester) async {
        await open(tester);
        ctrl.isInitialized.value = true;
        ctrl.state
          ..currentQuery.value = 'سؤال'
          ..searchedSections.assignAll([hadith])
          ..setSectionLoaded('hadith', true)
          ..setSectionResults('hadith', [
            for (var i = 0; i < 9; i++) result('hadith', .9 - i / 100),
          ])
          ..completedCards.addAll([for (var i = 0; i < 9; i++) 'hadith_$i']);
        await tester.pumpWidget(
          GetMaterialApp(
            locale: const Locale('ar'),
            translations: _Arabic(),
            home: Scaffold(body: SearchResultsList(ctrl: ctrl)),
          ),
        );
        await tester.pump(const Duration(milliseconds: 1));
        expect(find.text('من الحديث'), findsNothing);
        ctrl.state.introStreamed.value = true;
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('من الحديث'), findsOneWidget);
        final shown = tester
            .widgetList(find.byType(SearchResultCard, skipOffstage: false))
            .length;
        ctrl.state.showMore('hadith');
        await tester.pump(const Duration(seconds: 1));
        expect(
          tester
              .widgetList(find.byType(SearchResultCard, skipOffstage: false))
              .length,
          greaterThan(shown),
        );
      },
    );

    testWidgets('finding nothing says where it looked', (tester) async {
      await open(tester);
      ctrl.state.searchedSections.assignAll([hadith, fiqh]);
      await show(tester, NothingFound(state: ctrl.state));
      expect(find.text('لم أجد شيئاً عن هذا الموضوع'), findsOneWidget);
      expect(find.text('بُحث في: الحديث، الفقه'), findsOneWidget);
    });
  });
}

class _Arabic extends Translations {
  @override
  Map<String, Map<String, String>> get keys => {'ar': midadLocale('ar')};
}
