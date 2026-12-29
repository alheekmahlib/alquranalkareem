part of '../ai_search.dart';

/// منسّق محادثة مداد: يصنّف السؤال، ثم ينفّذ أدوات البحث التي يختارها النموذج.
///
/// **المبدأ الجوهري (مكافحة التحريف):** النموذج يختار أين يُبحث فقط. النصوص
/// تُنقل من نتائج MCP إلى البطاقات مباشرةً عبر [QuotationExtractor]، ورسالة
/// البحث ([SearchReport]) تُبنى من الأدوات المنفَّذة؛ فلا يرى المستخدم كلمة
/// كتبها النموذج.
///
/// فشل أداة لا يوقف السؤال: يُخبَر به النموذج ليصحّح طلبه، ويُذكر القسم
/// المتعذّر للمستخدم.
class UnifiedOrchestrator {
  UnifiedOrchestrator({
    LlmService? llm,
    McpClient? tafsir,
    McpClient? heekmah,
    McpClient? seerah,
    String? Function(int surah, int ayah)? ayahText,
  }) : _llm = llm ?? LlmService(),
       _ayahText = ayahText,
       _servers = {
         QuotationSource.tafsir: tafsir ?? McpClient.tafsir,
         QuotationSource.heekmah: heekmah ?? McpClient.heekmah,
         QuotationSource.seerah: seerah ?? McpClient.seerah,
       };

  final LlmService _llm;
  final Map<QuotationSource, McpClient> _servers;

  /// نص الآية المشكول من مصحف التطبيق إن توفر؛ الخادم يعيدها بلا تشكيل.
  final String? Function(int surah, int ayah)? _ayahText;

  /// جولة إجبارية ثم جولة حرة: تكفي لبحث ثم جلب، وتصحيح طلب فاشل. لا جولة
  /// صياغة بعدهما لأن نص النموذج لا يُعرض.
  static const int _maxToolRounds = 2;

  /// رفض ثابت للأسئلة الطائفية (تصنيف `sectarian`) — لا يُولَّد من الـ LLM
  /// لضمان رفض نظيف لا ينهار في حلقات تكرار مع النماذج الصغيرة.
  /// المساعد عربي فقط بتصميمه، لذا النص ثابت بالعربية كسائر نصوص المساعد.
  static const String _sectarianRefusal =
      'هذا السؤال يتعلق بمذهب الشيعة، وهو مذهب خارج عن ملّة الإسلام، '
      'ولذلك فهو خارج نطاق هذا المساعد المختص بالعلوم الإسلامية.\n\n'
      'يسعدني خدمتك في القرآن الكريم والحديث الشريف والفقه والعقيدة والسيرة النبوية، '
      'وفي فضائل الصحابة وآل البيت رضي الله عنهم.';

  /// رفض ثابت للأسئلة الخارجة عن العلوم الإسلامية (تصنيف `off_topic`).
  static const String _offTopicRefusal =
      'أنا مساعد متخصص في العلوم الإسلامية (القرآن والحديث والفقه والعقيدة والسيرة)، '
      'وهذا السؤال خارج نطاق تخصصي.\n\n'
      'يسعدني خدمتك في أي موضوع إسلامي.';

  static const _categories = {
    'quran',
    'hadith',
    'fiqh',
    'aqeedah',
    'seerah',
    'narrator',
    'mixed',
    'sectarian',
    'off_topic',
  };

  bool _isProcessing = false;

  /// يعالج آخر رسالة للمستخدم في [state] ويضيف إليها الرد أو رسالة الخطأ.
  ///
  /// [isCurrent] تعيد false إن بدأ المستخدم محادثة أخرى، فيُهمل الرد.
  Future<void> handleUserMessage({
    required String userText,
    required AiSearchState state,
    bool Function()? isCurrent,
  }) async {
    if (_isProcessing || userText.trim().isEmpty) return;
    _isProcessing = true;
    bool active() => isCurrent?.call() ?? true;

    state.assistantError.value = '';
    state.currentToolName.value = '';
    state.isAssistantThinking.value = true;
    try {
      final category = await _classify(state.assistantMessagesToOpenAi());
      if (!active()) return;
      log('Category: $category', name: 'Unified');
      if (category == 'sectarian' || category == 'off_topic') {
        state.addAssistantMessage(
          category == 'sectarian' ? _sectarianRefusal : _offTopicRefusal,
        );
        return;
      }

      final search = _Search(category);
      final error = await _runSearch(search, state, active);
      if (!active()) return;
      final report = search.report;
      if (search.hasAnswer) {
        final quotations = search.quotations.map(_withMushafText).toList();
        state.addAssistantMessage(
          report.toText(quotations),
          quotations: quotations,
          report: report,
        );
      } else {
        state.assistantError.value =
            (error ??
                    (report.unavailable.isEmpty
                        ? LlmFailure.unexpected
                        : LlmFailure.unreachable))
                .messageKey
                .tr;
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

  Quotation _withMushafText(Quotation quotation) {
    if (quotation.type != QuotationType.ayah) return quotation;
    final text = switch ((quotation.surah, quotation.ayah)) {
      (final int surah, final int ayah) => _ayahText?.call(surah, ayah),
      _ => null,
    };
    return text == null || text.isEmpty ? quotation : quotation.withText(text);
  }

  /// تصنيف السؤال في سياق المحادثة. عند الفشل `mixed`: البحث في كل المصادر.
  Future<String> _classify(List<Map<String, dynamic>> messages) async {
    try {
      final response = await _llm.chatCompletion(
        messages: messages,
        mode: MidadMode.classify,
      );
      final word = response.content.trim().toLowerCase();
      return _categories.contains(word) ? word : 'mixed';
    } on LlmException catch (e) {
      log('Classification failed: $e', name: 'Unified');
      return 'mixed';
    }
  }

  /// ينفّذ جولات البحث ويجمع نتائجها في [search]. يعيد سبب توقف النموذج إن
  /// توقف؛ وما جُمع قبله يبقى صالحاً للعرض.
  Future<LlmFailure?> _runSearch(
    _Search search,
    AiSearchState state,
    bool Function() active,
  ) async {
    final tools = await _toolsFor(search);
    if (tools.isEmpty) return LlmFailure.unreachable;
    final offered = [
      for (final (tool, _) in tools.values) tool.toOpenAiFunction(),
    ];
    final messages = [...state.assistantMessagesToOpenAi()];

    for (var round = 0; round < _maxToolRounds && active(); round++) {
      state.isAssistantThinking.value = true;
      final LlmResponse response;
      try {
        response = await _llm.chatCompletion(
          messages: messages,
          tools: offered,
          forceToolUse: round == 0,
        );
      } on LlmException catch (e) {
        log('$e', name: 'Unified');
        return e.failure;
      }
      if (!active() || !response.hasToolCalls) return null;

      messages.add({
        'role': 'assistant',
        'content': '',
        'tool_calls': [
          for (final call in response.toolCalls) call.toOpenAiJson(),
        ],
      });
      state.isAssistantThinking.value = false;
      for (final call in response.toolCalls) {
        final tool = tools[call.name];
        final String reply;
        if (tool == null) {
          // بعض النماذج تطلب أدوات لم تُعرض عليها.
          reply = 'أداة غير متاحة. المتاح: ${tools.keys.join('، ')}.';
        } else {
          state.currentToolName.value = call.name;
          reply = await _execute(call, tool.$2, search);
          if (!active()) return null;
        }
        messages.add({
          'role': 'tool',
          'tool_call_id': call.id,
          'content': reply,
        });
      }
      state.currentToolName.value = '';
    }
    return null;
  }

  // ─── الخوادم والأدوات ────────────────────────────────────────────

  /// خوادم التصنيف وأدواتها غير القرآنية.
  ///
  /// أدوات خادم التفسير (null: كلها) تُعرض مع كل تصنيف عدا الرواة، لأن السؤال
  /// الفقهي مثلاً قد يحتاج آية. وأسماء أدوات خادمي المكتبة مشتركة بينهما
  /// والبيانات مختلفة، فلكل خادم أدواته المحددة.
  static Map<QuotationSource, Set<String>?> _plan(String category) =>
      switch (category) {
        'quran' => {QuotationSource.tafsir: null},
        'hadith' || 'fiqh' || 'aqeedah' => {
          QuotationSource.tafsir: null,
          QuotationSource.heekmah: {'search_all_sections'},
        },
        'seerah' => {
          QuotationSource.tafsir: null,
          QuotationSource.seerah: {'search_seerah'},
        },
        'narrator' => {
          QuotationSource.seerah: {'search_narrator'},
        },
        _ => {
          QuotationSource.tafsir: null,
          QuotationSource.heekmah: {'search_all_sections'},
          QuotationSource.seerah: {'search_seerah', 'search_narrator'},
        },
      };

  /// الأدوات المتاحة للسؤال، بعد تهيئة خوادمه بالتوازي. الخادم المتعطل لا
  /// يوقف غيره، بل تُسجَّل أقسامه متعذّرة.
  Future<Map<String, (McpTool, QuotationSource)>> _toolsFor(
    _Search search,
  ) async {
    final plan = _plan(search.category);
    if (search.category == 'seerah' &&
        !await _isReady(QuotationSource.seerah)) {
      // في خادم الأقسام جزء من السيرة، يكفي بديلاً.
      plan
        ..remove(QuotationSource.seerah)
        ..[QuotationSource.heekmah] = {'search_all_sections'};
    }
    final ready = await Future.wait(plan.keys.map(_isReady));
    final tools = <String, (McpTool, QuotationSource)>{};
    for (final (index, MapEntry(key: source, value: names))
        in plan.entries.indexed) {
      if (!ready[index]) {
        for (final name in names ?? const {'fetch_ayah', 'fetch_tafsir'}) {
          search.markUnavailable(name);
        }
        continue;
      }
      for (final tool in _servers[source]!.tools) {
        if (names == null || names.contains(tool.name)) {
          tools[tool.name] = (tool, source);
        }
      }
    }
    return tools;
  }

  Future<bool> _isReady(QuotationSource source) async {
    try {
      await _servers[source]!.ensureInitialized();
      return true;
    } on McpException catch (e) {
      log('$e', name: 'Unified');
      return false;
    }
  }

  /// ينفّذ أداة ويضيف نصوصها إلى [search]. يعيد ما يُقال للنموذج عنها.
  Future<String> _execute(
    LlmToolCall call,
    QuotationSource source,
    _Search search,
  ) async {
    final arguments = _withKnownSources(call.arguments);
    if (!search.isNewCall(call.name, arguments)) {
      return 'نُفّذت هذه الأداة بالوسائط نفسها من قبل.';
    }
    final McpToolResult result;
    try {
      result = await _servers[source]!.callTool(call.name, arguments);
    } on McpException catch (e) {
      log('$e', name: 'Unified');
      search.markUnavailable(call.name, arguments);
      return 'تعذّر الوصول إلى مصدر هذه الأداة.';
    }
    if (result.isError) {
      log('${call.name} returned an error', name: 'Unified');
      // الوسائط الخاطئة (آية خارج السورة، رمز مجهول) بحثٌ بلا نتيجة، لا عطل.
      if (RegExp(r'validation error|is not a valid').hasMatch(result.text)) {
        search.markSearched(call.name, arguments);
      } else {
        search.markUnavailable(call.name, arguments);
      }
      final reason = result.text;
      return 'فشلت الأداة، صحّح الوسائط إن كان الخطأ فيها: '
          '${reason.length > 500 ? reason.substring(0, 500) : reason}';
    }
    final extraction = QuotationExtractor.extract(
      result: result,
      toolName: call.name,
      source: source,
      arguments: arguments,
      onlyType: call.name == 'search_all_sections'
          ? QuotationType.values.asNameMap()[search.category]
          : null,
    );
    search
      ..markSearched(call.name, arguments)
      ..add(extraction);
    log(
      '${call.name}: ${extraction.quotations.length} quotations',
      name: 'Unified',
    );
    return extraction.llmSummary;
  }

  /// أسماء شائعة تكتبها النماذج للتفاسير، ورموزها على الخادم.
  static const _sourceAliases = {
    'tabari': 'tabary',
    'ibn_kathir': 'katheer',
    'kathir': 'katheer',
    'ibn_katheer': 'katheer',
    'baghawi': 'baghawy',
    'sadi': 'saadi',
    'saady': 'saadi',
    'muyassar': 'moyassar',
    'qurtuby': 'qurtubi',
    'mukhtasar': 'mukhtasar_ar',
    'jalalain': 'jalalayn',
    'ibn_ashoor': 'ibn_ashur',
    'ibn_atiyya': 'ibn_atiyyah',
  };

  static Map<String, dynamic> _withKnownSources(Map<String, dynamic> args) {
    Object? known(Object? value) {
      if (value is! String) return value;
      final slug = value
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r"['’`]"), '')
          .replaceAll(RegExp(r'[\s-]+'), '_')
          .replaceFirst(RegExp(r'^(?:tafsir_)?(?:al_|as_)?'), '');
      return _sourceAliases[slug] ?? value;
    }

    return {
      for (final MapEntry(:key, :value) in args.entries)
        key: switch (key) {
          'source' => known(value),
          'sources' when value is List => value.map(known).toList(),
          'sources' when value is String => [known(value)],
          _ => value,
        },
    };
  }

  // ─── إكمال النصوص بطلب المستخدم ──────────────────────────────────

  /// النص الكامل لقطعة من خادم [source]، أو null عند الفشل. المعرّفات تتكرر
  /// بين الخوادم، فلا يُجرَّب خادم آخر.
  Future<String?> fetchFullPassage(
    QuotationSource source,
    int passageId,
  ) async {
    final quotations = await _fetch(source, 'fetch_passage', {'id': passageId});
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
      ).quotations;
    } on McpException catch (e) {
      log('$e', name: 'Unified');
      return const [];
    }
  }
}

/// ما جُمع أثناء البحث عن سؤال واحد.
class _Search {
  _Search(this.category);

  final String category;
  final _quotations = <String, Quotation>{};
  final _listings = <String, Quotation>{};
  final _calls = <String>{};
  final _searched = <MidadSection>{};
  final _unavailable = <MidadSection>{};

  bool isNewCall(String tool, Map<String, dynamic> arguments) =>
      _calls.add('$tool ${jsonEncode(arguments)}');

  void add(ExtractionResult extraction) {
    final target = extraction.isListing ? _listings : _quotations;
    for (final quotation in extraction.quotations) {
      target.putIfAbsent(quotation.identity, () => quotation);
    }
  }

  void markSearched(String tool, [Map<String, dynamic> args = const {}]) =>
      _searched.addAll(
        MidadSection.searchedBy(tool, category: category, arguments: args),
      );

  void markUnavailable(String tool, [Map<String, dynamic> args = const {}]) =>
      _unavailable.addAll(
        MidadSection.searchedBy(tool, category: category, arguments: args),
      );

  List<Quotation> get quotations =>
      List.unmodifiable((_quotations.isEmpty ? _listings : _quotations).values);

  /// هل يوجد ما يُقال للمستخدم: بحثٌ تمّ، ولو بلا نتيجة؟
  bool get hasAnswer => _searched.isNotEmpty;

  SearchReport get report => SearchReport(
    searched: {..._searched},
    unavailable: _unavailable.difference(_searched),
    isRuling: category == 'fiqh',
  );
}
