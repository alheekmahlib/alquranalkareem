part of '../ai_search.dart';

/// يحوّل نتيجة أداة MCP إلى نصوص منقولة.
///
/// **المبدأ الجوهري:** النصوص المنقولة من الكتب تُستخرج هنا مباشرةً من ردود
/// MCP ولا تُمرَّر للـ LLM إطلاقاً، فيستحيل تحريفها أو إعادة صياغتها.
///
/// لكل أداة من أدوات خادم التفسير (JSON) مستخرج خاص، والأداة غير المعروفة
/// لا تُعرض نتيجتها أبداً. أما خادما المكتبة فيعيدان Markdown مقسّماً بـ `###`.
abstract final class QuotationExtractor {
  /// خادم المكتبة يرتّب النتائج حسب الصلة، فنكتفي بالأعلى صلةً.
  static const int _maxLibraryResults = 3;
  static const int _maxAyahs = 10;
  static const int _maxTafsirExcerpts = 5;

  static const String _tafsirLabel = 'مركز تفسير (tafsir.net)';
  static const String _libraryLabel = 'مكتبة الحكمة';

  /// [arguments] وسائط الاستدعاء: بعض الردود لا تذكر الآية التي سُئل عنها.
  /// [limit] أقصى عدد لنتائج البحث؛ والافتراضي قليل لأنها لم تُفحص صلتها.
  static List<Quotation> extract({
    required McpToolResult result,
    required String toolName,
    required QuotationSource source,
    Map<String, dynamic> arguments = const {},
    int? limit,
  }) {
    if (source != QuotationSource.tafsir) {
      return _library(result.text, toolName, source, limit);
    }
    final objects = result.objects;
    if (objects == null || objects.isEmpty) return const [];
    if (toolName.startsWith('list_')) return _listing(objects.first, toolName);
    return _tafsir(objects, toolName, arguments, limit);
  }

  /// نتيجة من الكتب المحفوظة على الجهاز.
  static Quotation fromDevice(SearchResult result) {
    final book = result.metadata;
    final page = book.details['page_number'];
    final isAyah = book.type == 'quran';
    return Quotation(
      text: _clean(book.preview),
      type: isAyah
          ? QuotationType.ayah
          : QuotationType.values.asNameMap()[result.sectionId] ??
                QuotationType.tafsir,
      attribution: book.citation,
      sourceLabel: book.origin ?? 'midadDeviceBooks'.tr,
      bookSourceName: isAyah || book.source.isEmpty ? null : book.source,
      pageNumber: page is int ? page : null,
      hadithId: result.sectionId == 'hadith' ? book.id : null,
      surah: book.details['surah'] as int?,
      ayah: book.details['ayah'] as int?,
    );
  }

  // ─── خادم التفسير (JSON) ─────────────────────────────────────────

  static List<Quotation> _tafsir(
    List<Map<String, dynamic>> objects,
    String tool,
    Map<String, dynamic> arguments,
    int? limit,
  ) {
    final first = objects.first;
    return switch (tool) {
      'fetch_ayah' => [
        ?_ayah(first, tool),
        ..._ayahSciences(first, tool, arguments),
      ],
      'search_quran_text' =>
        objects
            .take(limit ?? _maxAyahs)
            .map((item) => _ayah(item, tool))
            .nonNulls
            .toList(),
      'fetch_tafsir' => _sources(
        first['tafsirs'],
        first,
        tool,
        QuotationType.tafsir,
      ),
      // أسباب النزول أقوال مروية عن الصحابة والتابعين.
      'fetch_nuzool_reason' => _sources(
        first['sources'],
        first,
        tool,
        QuotationType.scholar,
      ),
      'search_in_tafsir' => [
        for (final item in objects.take(limit ?? _maxTafsirExcerpts))
          ?_quote(
            tool: tool,
            type: QuotationType.tafsir,
            text: item['tafsir_excerpt_clean'] ?? item['tafsir_excerpt'],
            book: item['source_attribution'],
            place: item,
          ),
      ],
      'analyze_word' => [
        ?_facts(tool, {
          'الكلمة': first['word'],
          'المعنى': first['meaning'],
          'الإعراب': first['irab'],
          'الصرف': first['sarf'],
          'الجذر': first['root'],
          'تكرار الكلمة في القرآن': first['frequency'],
          'تكرار الجذر في القرآن': first['root_repetition_count'],
          'القراءات': _joined(
            _maps(first['qeraat']).map((entry) => entry['content']),
          ),
        }, place: arguments),
      ],
      'get_qeraat_variants' => [
        for (final entry in _maps(first['qeraat_entries']))
          ?_quote(
            tool: tool,
            type: QuotationType.quranScience,
            text: _joined([
              if (_plain(entry['word']) case final String word) '«$word»',
              for (final variant in _maps(entry['variants']))
                '${_plain(variant['reader'])}: ${_plain(variant['reading'])}',
              entry['note'],
              entry['context_note'],
            ]),
            place: first,
          ),
      ],
      'get_root_stats' when first['found'] != false => [
        ?_facts(tool, {
          'الجذر': first['root'],
          'عدد المواضع': first['occurrences'],
          'عدد السور': first['surahs_count'],
          'عدد الآيات': first['ayahs_count'],
          'عدد الصيغ': first['distinct_forms'],
        }),
      ],
      'find_root_occurrences' => [
        ?_quote(
          tool: tool,
          type: QuotationType.quranScience,
          text: _joined([
            if (_plain(arguments['root']) case final String root)
              'مواضع الجذر «$root»:',
            for (final item in objects)
              '${surahReference(item['surah'], item['ayah'])}: ${item['word']}',
          ]),
        ),
      ],
      'fetch_surah_info' || 'get_surah_statistics' => _surah(first, tool),
      'get_quran_overview' => [
        ?_facts(tool, {
          'عدد السور': first['total_surahs'],
          'السور المكية': first['makki_surahs'],
          'السور المدنية': first['madani_surahs'],
          'عدد الآيات': first['total_ayahs'],
          'عدد الكلمات': first['total_words'],
          'عدد الجذور': first['total_unique_roots'],
          'صفحات المصحف': first['mushaf_pages'],
          'آيات لها سبب نزول': first['ayahs_with_nuzool_info'],
        }),
      ],
      'get_page_fawaed' => [
        ?_quote(
          tool: tool,
          type: QuotationType.tafsir,
          text: _joined(first['items']),
          book: 'المختصر في تفسير القرآن الكريم',
          attributionTail: 'صفحة المصحف ${first['page']}',
        ),
      ],
      _ => const [],
    };
  }

  static Quotation? _ayah(Map<String, dynamic> item, String tool) => _quote(
    tool: tool,
    type: QuotationType.ayah,
    text: item['text_uthmani'] ?? item['text'],
    place: item,
  );

  /// علوم الآية التي يطلبها `include`، وأصحابها كما في فهرس الخادم.
  static const _sciences = {
    'irab': 'إعراب القرآن الكريم — إعراب الآيات',
    'gharib':
        'الميسر في غريب القرآن الكريم، مركز الدراسات القرآنية بمجمع الملك فهد '
        '(1433هـ)',
    'qiraat_ayah': 'الموسوعة القرآنية، إبراهيم بن إسماعيل الأبياري (ت. 1414هـ)',
    'tadabbur': 'هدايات القرآن الكريم — مصحف التدبّر',
    'tajweed': 'أحكام التجويد',
  };

  /// مصادر بديلة يعيدها الخادم في حقل العلم نفسه إن طُلبت برمزها.
  static const _scienceAlternatives = {
    'markaz_irab': (
      'irab',
      'إعراب القرآن الكريم، مركز تفسير للدراسات القرآنية',
    ),
    'gharib_siraj': (
      'gharib',
      'السراج في بيان غريب القرآن، محمد بن عبد العزيز الخضيري',
    ),
  };

  static Iterable<Quotation> _ayahSciences(
    Map<String, dynamic> ayah,
    String tool,
    Map<String, dynamic> arguments,
  ) sync* {
    final books = {..._sciences};
    for (final slug in arguments['include'] as List? ?? const []) {
      if (_scienceAlternatives[slug] case (final field, final book)) {
        books[field] = book;
      }
    }
    for (final MapEntry(key: field, value: book) in books.entries) {
      final quotation = _quote(
        tool: tool,
        type: QuotationType.quranScience,
        text: ayah[field],
        book: book,
        place: ayah,
      );
      if (quotation != null) yield quotation;
    }
  }

  static List<Quotation> _sources(
    Object? sources,
    Map<String, dynamic> place,
    String tool,
    QuotationType type,
  ) => [
    for (final entry in _maps(sources))
      ?_quote(
        tool: tool,
        type: type,
        // text_display نظيف وعلامات حواشيه مرقمة؛ أما text ففيه الحواشي
        // داخل النص.
        text: entry['text_display'] ?? entry['text_clean'] ?? entry['text'],
        book: entry['attribution'],
        place: place,
        slug: entry['source'],
        part: entry['part'],
        totalParts: entry['total_parts'],
        footnotes: [
          for (final note in _maps(entry['footnotes']))
            if (_plain(note['text']) case final String text)
              [?_plain(note['marker']), text].join(' '),
        ],
      ),
  ];

  static List<Quotation> _surah(Map<String, dynamic> info, String tool) {
    final surah = info['surah_no'];
    final statistics = info['statistics'] as Map? ?? const {};
    final place = {'surah': surah};
    Quotation? section(String title, Object? text) => _quote(
      tool: tool,
      type: QuotationType.quranScience,
      text: _plain(text),
      book: title,
      place: place,
    );
    return [
      ?_facts(tool, {
        'السورة': _joined(info['names'], '، ') ?? info['name'],
        'النزول': info['revelation_type'],
        'ترتيب النزول': info['revelation_order'],
        'عدد الآيات': info['ayah_count'],
        'عدد الكلمات': info['word_count'] ?? statistics['wordCount'],
        'عدد الحروف': info['char_count'] ?? statistics['charCount'],
        'المقصد': info['objectives'],
      }, place: place),
      ?section('التعريف بالسورة', info['intro_ar'] ?? info['names_info']),
      ?section('النزول', info['nuzool_info']),
      ?section('الفضائل', info['virtues']),
    ];
  }

  static List<Quotation> _listing(Map<String, dynamic> index, String tool) {
    final items = [
      for (final key in const [
        'items',
        'sources',
        'tafsir_sources',
        'science_sources',
      ])
        for (final item in _maps(index[key]))
          if (item['covered'] != false) item,
    ];
    final quotation = _quote(
      tool: tool,
      type: QuotationType.quranScience,
      text: _joined(items.map((item) => item['attribution'] ?? item['name'])),
      attributionTail: 'المصادر المتاحة',
    );
    return [?quotation];
  }

  // ─── خادما المكتبة (Markdown) ────────────────────────────────────

  static final _blockStart = RegExp(
    r'^(?=###\s+(?:النتيجة|القطعة|الراوي)\s)',
    multiLine: true,
  );

  /// صيغة كل نتيجة: سطر `### … معرّف N`، ثم النص، ثم سطر
  /// `المصدر: … | المؤلف: … | المرجع: … | القسم: …`.
  static List<Quotation> _library(
    String text,
    String tool,
    QuotationSource source,
    int? limit,
  ) {
    // بلا عناوين فهي رسالة من الخادم (لا توجد نتائج…) لا نص من كتاب.
    final blocks = text
        .split(_blockStart)
        .where((block) => block.startsWith('###'));
    return blocks
        .map((block) => _libraryBlock(block, tool, source))
        .nonNulls
        .take(limit ?? _maxLibraryResults)
        .toList();
  }

  static Quotation? _libraryBlock(
    String block,
    String tool,
    QuotationSource source,
  ) {
    final lines = block
        .replaceAll('**', '')
        .replaceFirst(RegExp(r'\n-{3,}\s*$'), '')
        .trimRight()
        .split('\n');
    final metaIndex = lines.lastIndexWhere(
      (line) => line.trim().startsWith('المصدر:'),
    );
    final meta = <String, String>{
      if (metaIndex > 0)
        for (final field in lines[metaIndex].split('|'))
          if (field.indexOf(':') case final int colon when colon > 0)
            field.substring(0, colon).trim(): field.substring(colon + 1).trim(),
    };
    final body = _clean(
      lines.sublist(1, metaIndex > 0 ? metaIndex : lines.length).join('\n'),
    );
    if (body.isEmpty) return null;

    // ترد مع الراوي تراجمه من كتب الرجال، وهي نصوص كتب لا بيانات راوٍ.
    final isNarrator = lines.first.contains('الراوي');
    final book = _cleanAttribution(meta['المصدر'] ?? '');
    final page = int.tryParse(
      RegExp(r'ص\s*\.?\s*(\d+)').firstMatch(meta['المرجع'] ?? '')?.group(1) ??
          '',
    );
    final type = isNarrator
        ? QuotationType.scholar
        : _librarySection(meta['القسم'] ?? meta['التصنيف'] ?? tool);
    // معرّف الراوي رقمه في جدول الرواة لا رقم مقطع، فلا يُجلب به نص.
    final id = isNarrator
        ? null
        : int.tryParse(
            RegExp(
                  r'(?:معرّف|القطعة رقم)\s*(\d+)',
                ).firstMatch(lines.first)?.group(1) ??
                '',
          );
    // الحديث الكامل يعلّمه الخادم «نص كامل» فلا بقية له تُجلب.
    final passageId = lines.first.contains('نص كامل') ? null : id;
    final attribution = [
      if (book.isNotEmpty) book,
      if (_cleanAttribution(meta['المؤلف'] ?? '') case final author
          when author.isNotEmpty)
        author,
      // الحديث يُنسب إلى كتابه ورقمه لا إلى صفحة.
      if (page != null)
        'ص $page'
      else if (_cleanAttribution(meta['المرجع'] ?? '') case final reference
          when reference.isNotEmpty)
        reference,
    ].join(' — ');
    return Quotation(
      text: body,
      type: type,
      attribution: attribution.isEmpty ? null : attribution,
      toolName: tool,
      sourceLabel: [
        if (_cleanAttribution(meta['النص من'] ?? '') case final origin
            when origin.isNotEmpty)
          origin,
        _libraryLabel,
      ].join(' — '),
      passageId: passageId,
      passageSource: passageId == null ? null : source,
      bookSourceName: book.isEmpty ? null : book,
      pageNumber: page,
      hadithId: type == QuotationType.hadith ? id : null,
    );
  }

  static QuotationType _librarySection(String section) {
    bool has(String ar, String en) =>
        section.contains(ar) || section.contains(en);
    if (has('تراجم', 'narrators')) return QuotationType.scholar;
    if (has('حديث', 'hadith')) return QuotationType.hadith;
    if (has('فقه', 'fiqh')) return QuotationType.fiqh;
    if (has('عقيد', 'aqeedah')) return QuotationType.aqeedah;
    if (has('سير', 'seerah') || section.contains('تاريخ')) {
      return QuotationType.seerah;
    }
    return QuotationType.other;
  }

  // ─── مساعدات ─────────────────────────────────────────────────────

  static Iterable<Map<String, dynamic>> _maps(Object? value) =>
      value is List ? value.whereType<Map<String, dynamic>>() : const [];

  /// نص نظيف، أو null إن خلت القيمة أو كانت بنية لا نعرف عرضها.
  static String? _plain(Object? value) {
    if (value is! String && value is! num) return null;
    final text = _clean('$value');
    return text.isEmpty ? null : text;
  }

  static String? _joined(Object? values, [String separator = '\n']) {
    if (values is! Iterable) return null;
    final text = values.map(_plain).nonNulls.join(separator);
    return text.isEmpty ? null : text;
  }

  /// بطاقة حقائق: سطر «الاسم: القيمة» لكل حقل حاضر. الأسماء جزء من محتوى
  /// عربي كأسماء حقول الراوي التي يرسلها الخادم، لا من نصوص الواجهة.
  static Quotation? _facts(
    String tool,
    Map<String, Object?> facts, {
    Map<String, dynamic> place = const {},
  }) => _quote(
    tool: tool,
    type: QuotationType.quranScience,
    text: _joined([
      for (final MapEntry(:key, :value) in facts.entries)
        if (_plain(value) case final String text) '$key: $text',
    ]),
    place: place,
  );

  static Quotation? _quote({
    required String tool,
    required QuotationType type,
    required Object? text,
    Object? book,
    Map<String, dynamic> place = const {},
    String? attributionTail,
    Object? slug,
    Object? part,
    Object? totalParts,
    List<String> footnotes = const [],
  }) {
    final body = _plain(text);
    if (body == null) return null;
    final surah = place['surah'];
    final ayah = place['ayah'];
    final bookName = _cleanAttribution(book is String ? book : '');
    final attribution = [
      if (bookName.isNotEmpty) bookName,
      ?surahReference(surah, ayah),
      ?attributionTail,
    ].join(' — ');
    return Quotation(
      text: body,
      type: type,
      attribution: attribution.isEmpty ? null : attribution,
      toolName: tool,
      sourceLabel: _tafsirLabel,
      bookSourceName: bookName.isEmpty ? null : bookName,
      footnotes: footnotes,
      surah: surah is int ? surah : null,
      ayah: ayah is int ? ayah : null,
      sourceSlug: slug is String ? slug : null,
      part: part is int ? part : 1,
      totalParts: totalParts is int ? totalParts : 1,
    );
  }

  /// يحذف من النسبة الروابط وأسماء التطبيقات والقواعد؛ يبقى الكتاب والمؤلف.
  static String _cleanAttribution(String value) => value
      .replaceAll(RegExp(r'https?://\S+'), '')
      .replaceAll(
        RegExp(
          'القرآن الكريم - مكتبة الحكمة|قاعدة بيانات (?:مركز تفسير|مكتبة الحكمة)'
          '|مكتبة الحكمة|tafsir\\.net|alheekmah-mcp',
        ),
        '',
      )
      .replaceAll(RegExp(r'^[—–|\s-]+|[—–|\s-]+$'), '');

  /// ينزع رموز الخادم التقنية ولا يمس ألفاظ النص.
  static String _clean(String text) => text
      .replaceAll(RegExp(r'</?m>|\uFEFF'), '')
      .replaceAll(RegExp(r'<br\s*/?>'), '\n')
      .replaceAll(RegExp(r'\r\n?'), '\n')
      .replaceAll(r'\n', '\n')
      // حاشية داخل النص: ¬الحاشية¥، وقد يقص الخادم النص قبل إغلاقها.
      .replaceAllMapped(
        RegExp(r'\s*¬([^¥]*)(?:¥|$)'),
        (match) => ' [${match.group(1)}]',
      )
      // عنوان فرعي في القراءات: ---{عند الوصل}---
      .replaceAllMapped(
        RegExp(r'-{3,}\{([^}\n]+)\}-{3,}'),
        (match) => '${match.group(1)}:',
      )
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}
