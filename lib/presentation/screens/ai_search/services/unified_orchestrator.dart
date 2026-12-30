part of '../ai_search.dart';

/// نتيجة البحث في الكتب المحفوظة على الجهاز.
typedef DeviceSearchResult = ({
  Set<MidadSection> searched,
  List<Quotation> quotations,
});

/// منسّق محادثة مداد: يجد نصوص الكتب المتعلقة بالسؤال ويعرضها كما هي.
///
/// 1. طلب آية أو تفسيرها بموضعها يُنفَّذ مباشرة بلا نموذج ([DirectQuestion]).
/// 2. غيره يُرسل إلى البوابة ([LlmService]) التي تبحث وتفحص الصلة.
/// 3. إن تعطلت البوابة يُبحث في خوادم الكتب بكلمات السؤال نفسها.
/// 4. وإن تعذّرت الخوادم كلها يُبحث في الكتب المحفوظة على الجهاز.
///
/// **المبدأ الجوهري (مكافحة التحريف):** النصوص تُنقل من نتائج البحث إلى
/// البطاقات مباشرةً عبر [QuotationExtractor]، ورسالة البحث ([SearchReport])
/// تُبنى من الأدوات المنفَّذة؛ فلا يرى المستخدم كلمة كتبها النموذج.
class UnifiedOrchestrator {
  UnifiedOrchestrator({
    LlmService? llm,
    McpClient? tafsir,
    McpClient? heekmah,
    McpClient? seerah,
    String? Function(int surah, int ayah)? ayahText,
    Future<DeviceSearchResult?> Function(String question)? searchDevice,
  }) : _llm = llm ?? LlmService(),
       _ayahText = ayahText,
       _searchDevice = searchDevice,
       _servers = {
         QuotationSource.tafsir: tafsir ?? McpClient.tafsir,
         QuotationSource.heekmah: heekmah ?? McpClient.heekmah,
         QuotationSource.seerah: seerah ?? McpClient.seerah,
       };

  final LlmService _llm;
  final Map<QuotationSource, McpClient> _servers;

  /// نص الآية المشكول من مصحف التطبيق إن توفر؛ الخادم يعيدها بلا تشكيل.
  final String? Function(int surah, int ayah)? _ayahText;

  /// بحث الكتب المحفوظة، ويعيد null إن لم يُحمَّل منها شيء.
  final Future<DeviceSearchResult?> Function(String question)? _searchDevice;

  /// رفض ثابت للأسئلة الطائفية — لا يُولَّد من النموذج.
  /// المساعد عربي فقط بتصميمه، لذا النص ثابت بالعربية كسائر نصوص المساعد.
  static const String _sectarianRefusal =
      'هذا السؤال يتعلق بمذهب الشيعة، وهو مذهب خارج عن ملّة الإسلام، '
      'ولذلك فهو خارج نطاق هذا المساعد المختص بالعلوم الإسلامية.\n\n'
      'يسعدني خدمتك في القرآن الكريم والحديث الشريف والفقه والعقيدة والسيرة النبوية، '
      'وفي فضائل الصحابة وآل البيت رضي الله عنهم.';

  /// رفض ثابت للأسئلة الخارجة عن العلوم الإسلامية.
  static const String _offTopicRefusal =
      'أنا مساعد متخصص في العلوم الإسلامية (القرآن والحديث والفقه والعقيدة والسيرة)، '
      'وهذا السؤال خارج نطاق تخصصي.\n\n'
      'يسعدني خدمتك في أي موضوع إسلامي.';

  /// يميّز السؤال الطائفي حين لا يوجد نموذج يفهمه. مطابق لما في البوابة.
  static final _sectarianWords = RegExp(
    'شيع[ةه]|الشيع|تشيع|رافض[ةه]|الروافض|[اإ]مامي[ةه]|اثن[ىي] ?عشري',
  );

  /// ما فحصت البوابة صلته يُعرض كله، وعددها محدود هناك.
  static const _maxReviewed = 10;

  /// قطع كل بحث في خوادم المكتبة؛ يُعرض أعلاها صلة فقط.
  static const _passagesPerSearch = 8;

  bool _isProcessing = false;

  /// يعالج آخر رسالة للمستخدم في [state] ويضيف إليها الرد أو رسالة الخطأ.
  ///
  /// [isCurrent] تعيد false إن بدأ المستخدم محادثة أخرى، فيُهمل الرد.
  Future<void> handleUserMessage({
    required String userText,
    required AiSearchState state,
    bool Function()? isCurrent,
  }) async {
    final question = userText.trim();
    if (_isProcessing || question.isEmpty) return;
    _isProcessing = true;
    bool active() => isCurrent?.call() ?? true;

    state.assistantError.value = '';
    state.currentToolName.value = '';
    state.isAssistantThinking.value = true;
    try {
      final search = _Search(state, active);
      final outcome = await _answer(question, search);
      if (!active()) return;
      switch (outcome) {
        case _Reply(:final text):
          state.addAssistantMessage(text);
        case _Failed(:final failure):
          state.assistantError.value = failure.messageKey.tr;
        case _Searched():
          final report = search.report;
          final quotations = search.quotations.map(_withMushafText).toList();
          state.addAssistantMessage(
            report.toText(quotations),
            quotations: quotations,
            report: report,
          );
      }
    } catch (e, stack) {
      log('Orchestrator error: $e\n$stack', name: 'Unified');
      if (active()) {
        state.assistantError.value = 'assistantUnexpectedError'.tr;
      }
    } finally {
      _isProcessing = false;
      if (active()) {
        state.isAssistantThinking.value = false;
        state.currentToolName.value = '';
      }
    }
  }

  Future<_Outcome> _answer(String question, _Search search) async {
    var failure = LlmFailure.unreachable;
    if (DirectQuestion.tryParse(question) case final direct?) {
      if (direct.isOutOfRange) {
        return _Reply(
          'midadAyahOutOfRange'.trParams({
            'surah': direct.surahName,
            'count': '${direct.ayahCount}',
          }),
        );
      }
      await _fetchDirectly(direct, search);
    } else {
      try {
        // آخر رسالة في السجل هي السؤال نفسه.
        final messages = search.state.assistantMessagesToOpenAi();
        final answer = await _llm.ask(
          question,
          history: messages.take(messages.length - 1).toList(),
        );
        if (!search.isActive()) return const _Searched();
        if (answer.refusal case final refusal?) return _refuse(refusal);
        await _addAnswer(answer, search);
      } on LlmException catch (e) {
        log('$e', name: 'Unified');
        failure = e.failure;
        if (const {
          LlmFailure.tooLarge,
          LlmFailure.rateLimited,
        }.contains(failure)) {
          return _Failed(failure);
        }
        if (_sectarianWords.hasMatch(question)) {
          return _refuse(MidadRefusal.sectarian);
        }
        if (search.isActive()) await _searchByWords(question, search);
      }
    }
    if (search.hasSearched || !search.isActive()) return const _Searched();

    final onDevice = await _searchDevice?.call(question);
    if (onDevice == null) return _Failed(failure);
    search.addFromDevice(onDevice);
    return const _Searched();
  }

  static _Reply _refuse(MidadRefusal refusal) => _Reply(switch (refusal) {
    MidadRefusal.sectarian => _sectarianRefusal,
    MidadRefusal.offTopic => _offTopicRefusal,
  });

  Quotation _withMushafText(Quotation quotation) {
    if (quotation.type != QuotationType.ayah) return quotation;
    final text = switch ((quotation.surah, quotation.ayah)) {
      (final int surah, final int ayah) => _ayahText?.call(surah, ayah),
      _ => null,
    };
    return text == null || text.isEmpty ? quotation : quotation.withText(text);
  }

  // ─── طرق البحث ───────────────────────────────────────────────────

  /// آية بموضعها: نصها من مصحف التطبيق إن أمكن، وتفسيرها من خادم التفسير.
  Future<void> _fetchDirectly(DirectQuestion direct, _Search search) async {
    final DirectQuestion(:surah, :ayah) = direct;
    if (direct.isTafsir) {
      return _execute(QuotationSource.tafsir, 'fetch_tafsir', {
        'surah': surah,
        'ayah': ayah,
        'sources': direct.sources.isEmpty
            ? const [DirectQuestion.defaultSource]
            : direct.sources,
      }, search);
    }
    final text = _ayahText?.call(surah, ayah);
    if (text == null || text.isEmpty) {
      return _execute(QuotationSource.tafsir, 'fetch_ayah', {
        'surah': surah,
        'ayah': ayah,
      }, search);
    }
    search
      ..markSearched('fetch_ayah')
      ..add([
        Quotation(
          text: text,
          type: QuotationType.ayah,
          toolName: 'fetch_ayah',
          attribution: surahReference(surah, ayah),
          sourceLabel: MidadSection.quran.labelKey.tr,
          surah: surah,
          ayah: ayah,
        ),
      ]);
  }

  Future<void> _addAnswer(MidadAnswer answer, _Search search) async {
    if (!answer.isReviewed) search.notice = SearchNotice.unreviewed;
    for (final call in answer.calls) {
      if (!search.isActive()) return;
      if (call.result case final result?) {
        _addResult(
          call,
          result,
          search,
          limit: answer.isReviewed ? _maxReviewed : null,
        );
      } else {
        // قد يصل الجهاز إلى خادم لم تصل إليه البوابة.
        await _execute(call.source, call.tool, call.arguments, search);
        if (call.tool.startsWith('search_') &&
            call.tool != 'search_narrator' &&
            search.hasSearched) {
          search.notice = SearchNotice.unreviewed;
        }
      }
    }
  }

  /// بحث بكلمات السؤال نفسها حين لا يوجد نموذج يختار ألفاظ البحث.
  Future<void> _searchByWords(String question, _Search search) async {
    search.notice = SearchNotice.unreviewed;
    final arguments = {'query': question, 'topK': _passagesPerSearch};
    for (final (source, tool) in const [
      (QuotationSource.heekmah, 'search_all_sections'),
      (QuotationSource.seerah, 'search_seerah'),
    ]) {
      if (!search.isActive()) return;
      await _execute(source, tool, arguments, search);
    }
  }

  /// ينفّذ أداة على خادمها مباشرة. تعذّر الخادم يُسجَّل ولا يوقف السؤال.
  Future<void> _execute(
    QuotationSource source,
    String tool,
    Map<String, dynamic> arguments,
    _Search search,
  ) async {
    search.state.isAssistantThinking.value = false;
    search.state.currentToolName.value = tool;
    try {
      final result = await _servers[source]!.callTool(tool, arguments);
      _addResult(
        MidadCall(source: source, tool: tool, arguments: arguments),
        result,
        search,
      );
    } on McpException catch (e) {
      log('$e', name: 'Unified');
      search.markUnavailable(tool, arguments);
    } finally {
      if (search.isActive()) {
        search.state.currentToolName.value = '';
        search.state.isAssistantThinking.value = true;
      }
    }
  }

  void _addResult(
    MidadCall call,
    McpToolResult result,
    _Search search, {
    int? limit,
  }) {
    final MidadCall(:tool, :arguments) = call;
    if (result.isError) {
      log('$tool returned an error', name: 'Unified');
      // الوسائط الخاطئة (آية خارج السورة، رمز مجهول) بحثٌ بلا نتيجة، لا عطل.
      if (RegExp(r'validation error|is not a valid').hasMatch(result.text)) {
        search.markSearched(tool, arguments);
      } else {
        search.markUnavailable(tool, arguments);
      }
      return;
    }
    search
      ..markSearched(tool, arguments)
      ..add(
        QuotationExtractor.extract(
          result: result,
          toolName: tool,
          source: call.source,
          arguments: arguments,
          limit: limit,
        ),
      );
  }

  // ─── إكمال النصوص بطلب المستخدم ──────────────────────────────────

  /// نص القطعة مع ما قبلها وما بعدها في كتابها، أو null عند الفشل.
  /// المعرّفات تتكرر بين الخوادم، فلا يُجرَّب خادم آخر.
  Future<String?> fetchFullPassage(
    QuotationSource source,
    int passageId,
  ) async {
    final quotations = await _fetch(source, 'fetch_passage', {
      'id': passageId,
      'neighbors': 1,
    });
    return quotations.firstOrNull?.text;
  }

  /// الجزء التالي من تفسير طويل، أو null عند الفشل.
  Future<Quotation?> fetchNextPart(Quotation quotation) async {
    if (!quotation.hasNextPart) return null;
    final quotations = await _fetch(
      QuotationSource.tafsir,
      quotation.toolName!,
      {
        'surah': quotation.surah,
        'ayah': quotation.ayah,
        'sources': [quotation.sourceSlug],
        'part': quotation.part + 1,
      },
    );
    final next = quotations.firstOrNull;
    return next?.part == quotation.part + 1 ? next : null;
  }

  Future<List<Quotation>> _fetch(
    QuotationSource source,
    String tool,
    Map<String, dynamic> arguments,
  ) async {
    try {
      final result = await _servers[source]!.callTool(tool, arguments);
      if (result.isError) return const [];
      return QuotationExtractor.extract(
        result: result,
        toolName: tool,
        source: source,
        arguments: arguments,
      );
    } on McpException catch (e) {
      log('$e', name: 'Unified');
      return const [];
    }
  }
}

/// ما يُعرض للمستخدم بعد معالجة سؤاله.
sealed class _Outcome {
  const _Outcome();
}

/// رد ثابت بلا بحث.
class _Reply extends _Outcome {
  const _Reply(this.text);
  final String text;
}

class _Failed extends _Outcome {
  const _Failed(this.failure);
  final LlmFailure failure;
}

/// تمّ البحث، ولو بلا نتيجة.
class _Searched extends _Outcome {
  const _Searched();
}

/// ما جُمع أثناء البحث عن سؤال واحد.
class _Search {
  _Search(this.state, this.isActive);

  final AiSearchState state;

  /// هل ما زالت محادثة السؤال مفتوحة؟
  final bool Function() isActive;

  SearchNotice? notice;
  final _quotations = <String, Quotation>{};
  final _searched = <MidadSection>{};
  final _unavailable = <MidadSection>{};

  void add(Iterable<Quotation> quotations) {
    for (final quotation in quotations) {
      _quotations.putIfAbsent(quotation.identity, () => quotation);
    }
  }

  void addFromDevice(DeviceSearchResult result) {
    notice = SearchNotice.onDevice;
    _searched.addAll(result.searched);
    // تعذُّر الخوادم مفهوم من التنبيه، فلا تُعدّد أقسامها.
    _unavailable.clear();
    add(result.quotations);
  }

  void markSearched(String tool, [Map<String, dynamic> args = const {}]) =>
      _searched.addAll(MidadSection.searchedBy(tool, arguments: args));

  void markUnavailable(String tool, [Map<String, dynamic> args = const {}]) =>
      _unavailable.addAll(MidadSection.searchedBy(tool, arguments: args));

  bool get hasSearched => _searched.isNotEmpty;

  List<Quotation> get quotations => List.unmodifiable(_quotations.values);

  SearchReport get report => SearchReport(
    searched: {..._searched},
    unavailable: _unavailable.difference(_searched),
    isRuling: _quotations.values.any((q) => q.type == QuotationType.fiqh),
    notice: notice,
  );
}
