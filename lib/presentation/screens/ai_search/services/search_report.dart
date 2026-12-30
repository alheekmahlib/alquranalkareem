part of '../ai_search.dart';

/// أقسام مصادر مداد كما تُسمّى للمستخدم.
enum MidadSection {
  quran('midadSectionQuran'),
  tafsir('midadSectionTafsir'),
  quranSciences('midadSectionQuranSciences'),
  hadith('midadSectionHadith'),
  fiqh('midadSectionFiqh'),
  aqeedah('midadSectionAqeedah'),
  seerah('midadSectionSeerah'),
  narrators('midadSectionNarrators');

  const MidadSection(this.labelKey);
  final String labelKey;

  /// قسم البحث الدلالي المحمّل على الجهاز ([SearchSection.id]).
  static MidadSection ofDevice(String sectionId) =>
      values.asNameMap()[sectionId] ?? tafsir;

  /// الأقسام التي بحثت فيها أداة.
  static Set<MidadSection> searchedBy(
    String tool, {
    Map<String, dynamic> arguments = const {},
  }) => switch (tool) {
    'fetch_ayah' => {
      quran,
      if (arguments['include'] case final List include when include.isNotEmpty)
        quranSciences,
    },
    'search_quran_text' ||
    'fetch_surah_info' ||
    'get_surah_statistics' ||
    'get_quran_overview' => {quran},
    'fetch_tafsir' ||
    'search_in_tafsir' ||
    'list_tafsir_sources' ||
    'get_page_fawaed' => {tafsir},
    'search_seerah' => {seerah},
    'search_narrator' => {narrators},
    'search_hadith' => {hadith},
    'search_fiqh' => {fiqh},
    'search_aqeedah' => {aqeedah},
    // السيرة على خادم آخر.
    'search_all_sections' => {hadith, fiqh, aqeedah},
    _ => {quranSciences},
  };
}

/// ما ينبغي أن يعرفه المستخدم عن طريقة البحث إن لم تكن المعتادة.
enum SearchNotice {
  /// لم يفحص نموذجٌ صلة النتائج بالسؤال.
  unreviewed('midadReportUnreviewed'),

  /// النتائج من الكتب المحفوظة على الجهاز لا من الخوادم.
  onDevice('midadReportOnDevice');

  const SearchNotice(this.labelKey);
  final String labelKey;
}

/// أين بُحث للإجابة عن سؤال. يُبنى من الأدوات التي نُفّذت فعلاً، لا من النموذج.
///
/// أعداد النصوص والكتب لا تُخزَّن هنا بل تُحسب من البطاقات المعروضة
/// ([books])، فلا تخالفها أبداً.
class SearchReport {
  const SearchReport({
    this.searched = const {},
    this.unavailable = const {},
    this.isRuling = false,
    this.notice,
  });

  final Set<MidadSection> searched;

  /// أقسام طُلبت وتعذّر الوصول إلى خادمها.
  final Set<MidadSection> unavailable;

  /// بين النصوص أحكام فقهية: تُضاف عبارة أنها ليست فتوى.
  final bool isRuling;

  final SearchNotice? notice;

  static List<MidadSection> _sections(Object? names) => [
    for (final name in names as List? ?? const [])
      ?MidadSection.values.asNameMap()[name],
  ];

  factory SearchReport.fromJson(Map<String, dynamic> json) => SearchReport(
    searched: _sections(json['s']).toSet(),
    unavailable: _sections(json['u']).toSet(),
    isRuling: json['f'] == true,
    notice: SearchNotice.values.asNameMap()[json['n']],
  );

  Map<String, dynamic> toJson() => {
    's': [for (final section in searched) section.name],
    if (unavailable.isNotEmpty)
      'u': [for (final section in unavailable) section.name],
    if (isRuling) 'f': true,
    'n': ?notice?.name,
  };

  static String labels(Set<MidadSection> sections) =>
      joinNames(sections.map((section) => section.labelKey.tr));

  /// يصل الأسماء بفاصلة لغة الواجهة.
  static String joinNames(Iterable<String> names) => names.join(
    const {'ar', 'ur', 'ku'}.contains(Get.locale?.languageCode) ? '، ' : ', ',
  );

  /// عدد النصوص المعروضة من كل كتاب بترتيب ظهورها. أجزاء النص الواحد تُعدّ
  /// نصاً واحداً، وما لا كتاب له يُنسب إلى مصدره العام.
  static Map<String, int> books(List<Quotation> quotations) {
    final works = <String, Set<String>>{};
    for (final quotation in quotations) {
      works.putIfAbsent(bookOf(quotation), () => {}).add(quotation.workKey);
    }
    return works.map((book, keys) => MapEntry(book, keys.length));
  }

  static String bookOf(Quotation quotation) {
    final book = quotation.bookSourceName?.trim() ?? '';
    final name = book.startsWith('كتاب ') ? book.substring(5).trim() : book;
    return name.isNotEmpty
        ? name
        : quotation.sourceLabel ?? 'quotationOther'.tr;
  }

  /// الرسالة نصاً عادياً: للنسخ والمشاركة ولسياق أسئلة المتابعة.
  String toText(List<Quotation> quotations) {
    final books = SearchReport.books(quotations);
    return [
      if (searched.isNotEmpty)
        'midadReportSearched'.trParams({'sections': labels(searched)}),
      if (unavailable.isNotEmpty)
        'midadReportUnavailable'.trParams({'sections': labels(unavailable)}),
      if (notice case final notice?) notice.labelKey.tr,
      if (books.isEmpty)
        'midadReportNothing'.tr
      else ...[
        'midadReportCount'.trParams({
          'count': '${books.values.fold(0, (sum, count) => sum + count)}',
        }),
        for (final MapEntry(key: book, value: count) in books.entries)
          '- $book: $count',
        if (isRuling) 'midadReportNotFatwa'.tr,
      ],
    ].join('\n');
  }
}
