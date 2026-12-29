import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/midad/support.dart';

void main() {
  /// كل أداة مع عيّنتها ووسائط استدعائها.
  const samples = <(String, String, Map<String, dynamic>)>[
    ('fetch_ayah', 'fetch_ayah', {'surah': 112, 'ayah': 1}),
    ('fetch_ayah', 'fetch_ayah_all_sciences', {'surah': 1, 'ayah': 4}),
    ('fetch_tafsir', 'fetch_tafsir', {'surah': 2, 'ayah': 255}),
    ('fetch_nuzool_reason', 'fetch_nuzool_reason', {'surah': 112, 'ayah': 1}),
    ('fetch_surah_info', 'fetch_surah_info', {'surah': 112}),
    ('get_surah_statistics', 'get_surah_statistics', {'surah': 112}),
    ('analyze_word', 'analyze_word', {'surah': 1, 'ayah': 2, 'word_no': 1}),
    ('get_qeraat_variants', 'get_qeraat_variants', {'surah': 1, 'ayah': 4}),
    ('get_root_stats', 'get_root_stats', {'root': 'صبر'}),
    ('find_root_occurrences', 'find_root_occurrences', {'root': 'صبر'}),
    ('search_quran_text', 'search_quran_text', {'query': 'صبر'}),
    ('search_in_tafsir', 'search_in_tafsir', {'query': 'الصبر'}),
    ('get_quran_overview', 'get_quran_overview', {}),
    ('get_page_fawaed', 'get_page_fawaed', {'page': 3}),
    ('list_all_sources', 'list_all_sources', {}),
    ('list_tafsir_sources', 'list_tafsir_sources', {}),
    ('list_science_sources', 'list_science_sources', {}),
    ('list_sources_for_ayah', 'list_sources_for_ayah', {'surah': 1, 'ayah': 1}),
  ];

  for (final (tool, fixture, arguments) in samples) {
    test('$fixture gives readable text, never raw JSON', () {
      final result = midadExtract(tool, fixture: fixture, arguments: arguments);
      expect(result.quotations, isNotEmpty);
      for (final quotation in result.quotations) {
        expect(quotation.text.trim(), isNotEmpty);
        for (final shown in [
          quotation.text,
          quotation.attribution ?? '',
          result.llmSummary,
          ...quotation.footnotes,
        ]) {
          expect(shown, isNot(matches(RegExp(r'"\w+"\s*:'))));
          expect(shown, isNot(matches(RegExp('</?m>|[¬¥]|---|<br'))));
          expect(shown, isNot(contains('null')));
        }
      }
    });
  }

  test('the model is told what was found but never sees the texts', () {
    for (final (tool, fixture, arguments) in samples) {
      final result = midadExtract(tool, fixture: fixture, arguments: arguments);
      if (result.isListing) continue;
      for (final quotation in result.quotations) {
        if (quotation.text.length < 40) continue;
        expect(
          result.llmSummary,
          isNot(contains(quotation.text.substring(0, 40))),
          reason: fixture,
        );
      }
    }
  });

  test('a tafsir part keeps what is needed to ask for the next part', () {
    final quotation = midadExtract('fetch_tafsir').quotations.single;
    expect(quotation.type, QuotationType.tafsir);
    expect(quotation.attribution, contains('سورة البقرة — آية 255'));
    expect(quotation.bookSourceName, contains('السعدي'));
    expect((quotation.sourceSlug, quotation.part), ('saadi', 1));
    expect(quotation.totalParts, greaterThan(1));
    expect(quotation.hasNextPart, isTrue);
  });

  test('ayah sciences become separate attributed cards', () {
    final quotations = midadExtract(
      'fetch_ayah',
      fixture: 'fetch_ayah_all_sciences',
    ).quotations;
    expect(quotations.first.type, QuotationType.ayah);
    expect(quotations.skip(1).map((q) => q.bookSourceName).toSet().length, 5);
    expect(
      quotations.skip(1).map((q) => q.type),
      everyElement(QuotationType.quranScience),
    );
  });

  test('an alternative science source is attributed to its own book', () {
    final quotations = midadExtract(
      'fetch_ayah',
      fixture: 'fetch_ayah_all_sciences',
      arguments: {
        'include': ['markaz_irab'],
      },
    ).quotations;
    expect(
      quotations.map((q) => q.bookSourceName),
      contains(contains('مركز تفسير للدراسات القرآنية')),
    );
  });

  test('several search hits give one card per ayah', () {
    final result = midadExtract('search_quran_text');
    expect(result.quotations, hasLength(2));
    expect(result.quotations.map((q) => q.identity).toSet(), hasLength(2));
    final first = result.quotations.first;
    expect(result.llmSummary, contains('${first.surah}:${first.ayah}'));
  });

  test('a word analysis takes its place from the call arguments', () {
    final quotation = midadExtract(
      'analyze_word',
      arguments: {'surah': 1, 'ayah': 2, 'word_no': 1},
    ).quotations.single;
    expect(quotation.attribution, 'سورة الفاتحة — آية 2');
    expect(quotation.text, contains('الإعراب: '));
  });

  test('nothing is shown when the server has nothing', () {
    final nuzool = midadExtract(
      'fetch_nuzool_reason',
      fixture: 'fetch_nuzool_reason_unavailable',
    );
    expect(nuzool.quotations, isEmpty);
    expect(nuzool.llmSummary, contains('لم يثبت'));
    expect(
      midadExtract(
        'search_quran_text',
        fixture: 'search_quran_text_empty',
      ).quotations,
      isEmpty,
    );
    final missingRoot = QuotationExtractor.extract(
      result: const McpToolResult(['{"root":"زقلط","found":false}']),
      toolName: 'get_root_stats',
      source: QuotationSource.tafsir,
    );
    expect(missingRoot.quotations, isEmpty);
  });

  test('results of an unknown tool are not shown', () {
    final result = QuotationExtractor.extract(
      result: const McpToolResult(['{"secret":"x"}']),
      toolName: 'new_server_tool',
      source: QuotationSource.tafsir,
    );
    expect(result.quotations, isEmpty);
  });

  test('library hits carry book, page and passage id', () {
    final quotations = midadExtract(
      'search_all_sections',
      source: QuotationSource.heekmah,
    ).quotations;
    expect(quotations, isNotEmpty);
    expect(quotations.length, lessThanOrEqualTo(3));
    for (final quotation in quotations) {
      expect(quotation.bookSourceName, isNotEmpty);
      expect(quotation.passageId, isNotNull);
      expect(quotation.passageSource, QuotationSource.heekmah);
      expect(quotation.text, isNot(contains('المصدر:')));
      expect(quotation.text, isNot(contains('###')));
      expect(quotation.text, isNot(contains('---')));
    }
  });

  test('library hits outside the section of the question are left out', () {
    final all = midadExtract(
      'search_all_sections',
      source: QuotationSource.heekmah,
    ).quotations;
    final type = all.first.type;
    expect(
      midadExtract(
        'search_all_sections',
        source: QuotationSource.heekmah,
        onlyType: type,
      ).quotations.map((q) => q.type),
      everyElement(type),
    );
    expect(
      midadExtract(
        'search_all_sections',
        source: QuotationSource.heekmah,
        onlyType: QuotationType.ayah,
      ).quotations,
      isEmpty,
    );
  });

  test('a narrator is a biography without a fetchable passage', () {
    final quotations = midadExtract(
      'search_narrator',
      source: QuotationSource.seerah,
    ).quotations;
    expect(quotations, isNotEmpty);
    expect(quotations.first.passageId, isNull);
    expect(quotations.first.text, contains('الاسم:'));
  });

  test('a server message without results is not quoted as a book', () {
    final result = QuotationExtractor.extract(
      result: const McpToolResult(['لا توجد نتائج مطابقة لهذا البحث.']),
      toolName: 'search_seerah',
      source: QuotationSource.seerah,
    );
    expect(result.quotations, isEmpty);
  });

  test('surah references cover the mushaf and nothing beyond it', () {
    expect(surahReference(1), 'سورة الفاتحة');
    expect(surahReference(114, 6), 'سورة الناس — آية 6');
    expect(surahReference(0), isNull);
    expect(surahReference(115), isNull);
    expect(surahReference('2'), isNull);
  });
}
