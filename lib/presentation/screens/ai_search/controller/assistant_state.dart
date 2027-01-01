part of '../ai_search.dart';

/// نماذج الأدوار في محادثة المساعد (موافقة لأدوار OpenAI).
enum ChatRole { user, assistant, tool }

/// الخادم الذي جاء منه النص.
enum QuotationSource { tafsir, heekmah, seerah }

/// نوع النص المنقول من مصدر موثوق (يحدّد شكل العرض في QuotationCard).
enum QuotationType {
  hadith('quotationHadith'),
  ayah('quotationAyah'),
  tafsir('quotationTafsir'),
  scholar('quotationScholar'),
  fiqh('quotationFiqh'),
  aqeedah('quotationAqeedah'),
  seerah('quotationSeerah'),

  /// إعراب وقراءات وجذور وإحصاءات ونحوها.
  quranScience('midadSectionQuranSciences'),
  other('quotationOther');

  const QuotationType(this.labelKey);
  final String labelKey;
}

/// نصٌّ منقولٌ حرفياً من مصدر موثوق (كتاب/تفسير/حديث) — لا يُمرَّر للـ LLM إطلاقاً.
///
/// يُؤخذ مباشرة من نتائج أدوات MCP ويُعرض للمستخدم في بطاقة اقتباس مميزة،
/// لضمان نسخٍ حرفيٍّ بلا أي تحريف أو إعادة صياغة.
class Quotation {
  /// النص الأصلي حرفياً من MCP (لا يُمَس ولا يُعاد صياغته).
  final String text;

  /// نسبة النص كما تُعرض: الكتاب والمؤلف، والصفحة أو السورة والآية.
  final String? attribution;

  /// نوع النص المنقول (يحدّد التصميم البصري في QuotationCard).
  final QuotationType type;

  /// الأداة التي جلبت هذا النص؛ يُعاد استدعاؤها لجلب الجزء التالي.
  final String? toolName;

  /// نسبة المصدر العام (مثل «مركز تفسير» أو «مكتبة الحكمة») — للعرض فقط.
  final String? sourceLabel;

  /// المعرّف الرقمي للقطعة في خادم MCP (لجلب النص الكامل عبر fetch_passage).
  /// موجود لنتائج البحث في الأقسام فقط.
  final int? passageId;

  /// الخادم الذي أصدر المعرّف؛ المعرّف وحده ليس فريداً بين الخوادم.
  final QuotationSource? passageSource;

  /// اسم الكتاب كما جاء من MCP. تُجمع به النتائج في رسالة البحث، ومع
  /// [pageNumber] يُنتقل به إلى صفحة الكتاب في المكتبة.
  final String? bookSourceName;

  /// رقم الصفحة في الكتاب (مستخرج من حقل المرجع في MCP).
  final int? pageNumber;

  /// معرّف الحديث في مصدره، تُعرف به صفحته من الكتاب ([HadithPages]). يبقى
  /// ولو لم يكن للنص بقية تُجلب بـ [passageId].
  final int? hadithId;

  /// حواشي الكتاب (فروق النسخ، تخريج الأحاديث) مرقمةً.
  final List<String> footnotes;

  /// الآية التي يتعلق بها النص، إن وُجدت.
  final int? surah;
  final int? ayah;

  /// رمز المصدر على خادم التفسير (مثل `tabary`)، يلزم لجلب الجزء التالي.
  final String? sourceSlug;

  /// رقم هذا الجزء من [totalParts]: الخادم يقسم التفاسير الطويلة.
  final int part;
  final int totalParts;

  const Quotation({
    required this.text,
    required this.type,
    this.attribution,
    this.toolName,
    this.sourceLabel,
    this.passageId,
    this.passageSource,
    this.bookSourceName,
    this.pageNumber,
    this.hadithId,
    this.footnotes = const [],
    this.surah,
    this.ayah,
    this.sourceSlug,
    this.part = 1,
    this.totalParts = 1,
  });

  /// هل بقيت من النص أجزاء على الخادم يمكن طلبها؟
  bool get hasNextPart =>
      part < totalParts &&
      toolName != null &&
      sourceSlug != null &&
      surah != null &&
      ayah != null;

  /// هوية النص دون رقم الجزء: أجزاء التفسير الواحد نصٌّ واحد.
  String get workKey {
    if (passageId != null) return '${passageSource?.name}:$passageId';
    if (surah != null && ayah != null) {
      if (type == QuotationType.ayah) return 'ayah:$surah:$ayah';
      if (sourceSlug != null) return '$toolName:$sourceSlug:$surah:$ayah';
    }
    return '${type.name}:$text';
  }

  /// هوية هذا الجزء، لمنع عرض النص نفسه مرتين.
  String get identity => '$workKey#$part';

  /// هوية الجزء الذي يلي هذا الجزء.
  String get nextIdentity => '$workKey#${part + 1}';

  /// النص بعد جلبه كاملاً؛ لا يبقى له معرّف لأن زر الجلب لم يعد لازماً.
  Quotation withFullText(String fullText) => _copy(text: fullText);

  /// الآية نفسها بنص آخر (المشكول من المصحف).
  Quotation withText(String text) =>
      _copy(text: text, passageId: passageId, passageSource: passageSource);

  Quotation _copy({
    required String text,
    int? passageId,
    QuotationSource? passageSource,
  }) => Quotation(
    text: text,
    passageId: passageId,
    passageSource: passageSource,
    type: type,
    attribution: attribution,
    toolName: toolName,
    sourceLabel: sourceLabel,
    bookSourceName: bookSourceName,
    pageNumber: pageNumber,
    hadithId: hadithId,
    footnotes: footnotes,
    surah: surah,
    ayah: ayah,
    sourceSlug: sourceSlug,
    part: part,
    totalParts: totalParts,
  );

  factory Quotation.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final value = (json[key] as String?)?.trim();
      return value == null || value.isEmpty ? null : value;
    }

    return Quotation(
      text: json['tx'] as String? ?? '',
      attribution: text('at'),
      type: QuotationType.values.asNameMap()[json['tp']] ?? QuotationType.other,
      toolName: json['tn'] as String?,
      sourceLabel: text('sl'),
      passageId: json['pid'] as int?,
      passageSource: QuotationSource.values.asNameMap()[json['ps']],
      bookSourceName: text('bn'),
      pageNumber: json['pg'] as int?,
      hadithId: json['hid'] as int?,
      footnotes: [for (final note in json['fn'] as List? ?? const []) '$note'],
      surah: json['su'] as int?,
      ayah: json['ay'] as int?,
      sourceSlug: text('sg'),
      part: json['pt'] as int? ?? 1,
      totalParts: json['tl'] as int? ?? 1,
    );
  }

  Map<String, dynamic> toJson() => {
    'tx': text,
    if (attribution != null && attribution!.isNotEmpty) 'at': attribution,
    'tp': type.name,
    'tn': ?toolName,
    if (sourceLabel != null && sourceLabel!.isNotEmpty) 'sl': sourceLabel,
    'pid': ?passageId,
    'ps': ?passageSource?.name,
    if (bookSourceName != null && bookSourceName!.isNotEmpty)
      'bn': bookSourceName,
    'pg': ?pageNumber,
    'hid': ?hadithId,
    if (footnotes.isNotEmpty) 'fn': footnotes,
    'su': ?surah,
    'ay': ?ayah,
    'sg': ?sourceSlug,
    if (totalParts > 1) ...{'pt': part, 'tl': totalParts},
  };
}

/// رسالة واحدة في محادثة المساعد الذكي.
class ChatMessage {
  final ChatRole role;
  final String content;

  /// اسم الأداة المرتبطة (لرسائل role=tool فقط).
  final String? toolName;

  /// النصوص المنقولة من مصادر موثوقة المرتبطة بهذه الرسالة (لرسائل role=assistant).
  ///
  /// هذه الاقتباسات تُؤخذ مباشرة من نتائج MCP دون تمريرها للـ LLM، وتُعرض
  /// للمستخدم في بطاقات اقتباس مميزة أسفل مقدمة المساعد. تضمن نسخاً حرفياً بلا تحريف.
  final List<Quotation> quotations;

  /// أين بُحث للإجابة عن السؤال؛ null لرسائل المستخدم والردود الثابتة
  /// والمحادثات المحفوظة قبل إضافته.
  final SearchReport? report;

  /// تقييم المستخدم للإجابة؛ null إن لم يقيّمها.
  final bool? isHelpful;

  const ChatMessage({
    required this.role,
    required this.content,
    this.toolName,
    this.quotations = const [],
    this.report,
    this.isHelpful,
  });

  ChatMessage withQuotations(List<Quotation> quotations) =>
      _copy(quotations: quotations);

  ChatMessage withRating(bool isHelpful) => _copy(isHelpful: isHelpful);

  ChatMessage _copy({List<Quotation>? quotations, bool? isHelpful}) =>
      ChatMessage(
        role: role,
        content: content,
        toolName: toolName,
        quotations: quotations ?? this.quotations,
        report: report,
        isHelpful: isHelpful ?? this.isHelpful,
      );

  bool get isUser => role == ChatRole.user;
  bool get isAssistant => role == ChatRole.assistant;
  bool get isTool => role == ChatRole.tool;

  /// هل تحوي الرسالة اقتباسات منقولة؟
  bool get hasQuotations => quotations.isNotEmpty;

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final roleStr = json['r'] as String? ?? 'user';
    final rawQuotations = json['qs'] as List? ?? [];
    return ChatMessage(
      role: roleStr == 'assistant'
          ? ChatRole.assistant
          : roleStr == 'tool'
          ? ChatRole.tool
          : ChatRole.user,
      content: json['c'] as String? ?? '',
      toolName: json['t'] as String?,
      quotations: rawQuotations
          .map((q) => Quotation.fromJson(q as Map<String, dynamic>))
          .toList(growable: false),
      report: json['sr'] is Map<String, dynamic>
          ? SearchReport.fromJson(json['sr'] as Map<String, dynamic>)
          : null,
      isHelpful: json['hf'] as bool?,
    );
  }

  Map<String, dynamic> toJson() => {
    'r': role.name,
    'c': content,
    if (toolName != null) 't': toolName,
    if (quotations.isNotEmpty) 'qs': quotations.map((q) => q.toJson()).toList(),
    if (report != null) 'sr': report!.toJson(),
    'hf': ?isHelpful,
  };
}
