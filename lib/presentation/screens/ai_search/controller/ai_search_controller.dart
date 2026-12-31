part of '../ai_search.dart';

class AiSearchController extends GetxController {
  AiSearchController({LlmService? llm, DeviceSearch? device})
    : _llm = llm ?? LlmService(),
      _device = device ?? DeviceSearch();

  static AiSearchController get instance =>
      GetInstance().putOrFind(() => AiSearchController());

  final state = AiSearchState();
  final DeviceSearch _device;
  final _chatHistoryService = ChatHistoryService();
  final LlmService _llm;
  late final _unifiedOrchestrator = UnifiedOrchestrator(
    llm: _llm,
    ayahText: _mushafText,
    searchDevice: _searchDeviceBooks,
  );

  /// متحكم التمرير لقائمة رسائل المساعد الموحَّد.
  final ScrollController assistantScrollController = ScrollController();
  bool _isProcessing = false;
  int _conversationGeneration = 0;
  int _seenMessages = 0;
  String? _assistantHistoryId;
  String? _assistantHistoryTitle;

  // Track active downloads per section
  final Map<String, CancelToken> _cancelTokens = {};
  final isInitialized = false.obs;
  static const _keyX = 'floating_menu_x';
  static const _keyY = 'floating_menu_y';

  Offset floatingMenuPosition = const Offset(16, 0);

  /// Call when the AI search screen first opens
  Future<void>? _initialization;

  Future<void> ensureInitialized() {
    return _initialization ??= _initialize();
  }

  Future<void> _initialize() async {
    await _initCheck();
  }

  @override
  void onInit() {
    super.onInit();
    loadPosition();
    // تهيئة idempotent عند فتح الشاشة لا عند إقلاع التطبيق (الكنترولر
    // يُنشأ أول مرة يُبنى فيها تبويب مداد): من افتتح الشاشة على وضع
    // المساعد لا يمرّ بطريق شاشة الدلالي التي كانت تستدعيها.
    ensureInitialized();
    // زامن حالة "هل يوجد نص؟" مع حقل الإدخال ليُعيد بناء زر الإرسال.
    state.searchTextEditing.addListener(_syncInputText);
    // مرّر قائمة رسائل المساعد للأسفل مع كل رسالة، إلا النصوص المنقولة:
    // تبدأ قراءتها من رسالة البحث أعلاها لا من آخرها.
    ever<List<ChatMessage>>(state.assistantMessages, (messages) {
      final isNew = messages.length > _seenMessages;
      _seenMessages = messages.length;
      if (isNew && messages.last.quotations.isEmpty) _scrollAssistantToBottom();
    });
    // استعد الوضع المحفوظ (دلالي ↔ مساعد).
    _restoreMidasMode();
    // احفظ الوضع تلقائياً عند تغييره.
    ever<MidasMode>(state.midasMode, (mode) => _saveMidasMode(mode));
    _watchMidadTourStart();
  }

  /// يشغّل جولتي مداد تلقائياً أول مرة: الكاملة (أو القصيرة بحسب حالة
  /// الشاشة) بعد اكتمال التهيئة، وجولة المساعد عند أول انتقال إليه قبل
  /// تحميل أي قسم فلا يبقى شرحه محبوساً في الجولة الكاملة. يعمل النداء
  /// عند اكتمال التهيئة والدخول إلى وضع المساعد وكل حدث تنقل، ويبدأ مع كون
  /// شاشة مداد هي الجارية، فلا تبدأ الجولة فوق شاشة أخرى. علم «مرة واحدة»
  /// لكل جولة في AppTour يمنع تكرارها مهما تعددت النداءات.
  void _watchMidadTourStart() {
    ever<bool>(isInitialized, (_) => _startMidadTourWhenReady());
    ever<MidasMode>(state.midasMode, (_) => _startMidadTourWhenReady());
    ever(routeChanges, (_) => _startMidadTourWhenReady());
  }

  void _startMidadTourWhenReady() {
    if (!isInitialized.value) return;
    startTourWhenSectionShows(AppSection.midad, () {
      AppTour.instance.startMidadTourOnce();
      if (state.midasMode.value == MidasMode.assistant) {
        AppTour.instance.startMidadAssistantTourOnce();
      }
    });
  }

  static const _midasModeKey = 'ai_search_midas_mode';

  /// يستعيد الوضع المحفوظ (دلالي ↔ مساعد) من GetStorage.
  void _restoreMidasMode() {
    try {
      final saved = GetStorage().read<String>(_midasModeKey);
      if (saved == 'assistant') {
        state.midasMode.value = MidasMode.assistant;
      } else {
        state.midasMode.value = MidasMode.semantic;
      }
    } catch (_) {
      state.midasMode.value = MidasMode.semantic;
    }
  }

  /// يحفظ الوضع الحالي في GetStorage.
  void _saveMidasMode(MidasMode mode) {
    try {
      GetStorage().write(_midasModeKey, mode.name);
    } catch (_) {}
  }

  /// نص الآية المشكول من المصحف المضمّن، أو null إن لم يُحمَّل بعد أو كان
  /// القارئ على رواية غير حفص (عدّ آياتها يختلف عن عدّ الخادم).
  static String? _mushafText(int surah, int ayah) {
    final quran = QuranCtrl.instance;
    if (!quran.isHafs) return null;
    return quran.surahs
        .firstWhereOrNull((s) => s.surahNumber == surah)
        ?.ayahs
        .firstWhereOrNull((a) => a.ayahNumber == ayah)
        ?.text;
  }

  void _syncInputText() {
    state.hasInputText.value = state.searchTextEditing.text.trim().isNotEmpty;
  }

  void _scrollAssistantToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!assistantScrollController.hasClients) return;
      final max = assistantScrollController.position.maxScrollExtent;
      assistantScrollController.animateTo(
        max,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _initCheck() async {
    try {
      state.loadEnabledSections();
      state.loadUpgradeChoice();
      final isFirstTime = state.enabledSections.isEmpty;
      await _refreshDevice();
      // First time (no saved prefs): auto-enable all downloaded sections
      if (isFirstTime) {
        state.enabledSections.addAll([
          for (final section in SearchSection.all)
            if (state.isSectionLoaded(section.id).value) section.id,
        ]);
      }
      state.saveEnabledSections();
    } catch (e) {
      log('[AiSearch] _initCheck error: $e');
    } finally {
      isInitialized.value = true;
    }
  }

  /// يقرأ ما على الجهاز من الملفات. لا يحمّل شيئًا في الذاكرة.
  Future<void> _refreshDevice() async {
    state.isSharedLoaded.value = await _device.hasModel();
    final outdated = <SearchSection>[];
    for (final section in SearchSection.all) {
      final version = await _device.versionOf(section);
      state.setSectionLoaded(section.id, version != SectionVersion.none);
      if (version == SectionVersion.old && section.file != null) {
        outdated.add(section);
      }
    }
    state.oldBytes.value = outdated.isEmpty ? 0 : await _device.oldBytes();
    state.outdatedSections.value = outdated;
  }

  /// ينزّل نموذج البحث، ويلزم قبل أي قسم. يعيد false إن لم يكتمل.
  Future<bool> downloadShared() async {
    if (_cancelTokens.containsKey('shared')) return false;
    final cancelToken = _cancelTokens['shared'] = CancelToken();
    state.sharedProgress.value = 0;
    state.sharedStatus.value = '';
    state.isSharedDownloading.value = true;
    try {
      return await _runDownload(
        cancelToken,
        () => _device.downloadModel(
          onProgress: (p) => state.sharedProgress.value = p,
          onCheck: () => state.sharedStatus.value = 'midadCheckingDownload'.tr,
          cancelToken: cancelToken,
        ),
      );
    } finally {
      state.isSharedDownloading.value = false;
      _cancelTokens.remove('shared');
    }
  }

  /// ينزّل القسم، أو يرقّيه إن كان محمّلًا بإصداره السابق. يعيد false إن لم
  /// يكتمل، ويبقى السابق يعمل.
  Future<bool> downloadSection(SearchSection section) async {
    if (!state.isSharedLoaded.value || _cancelTokens.containsKey(section.id)) {
      return false;
    }
    final cancelToken = _cancelTokens[section.id] = CancelToken();
    final isNew = !state.isSectionLoaded(section.id).value;
    state.resetSectionProgress(section.id);
    state.setSectionDownloading(section.id, true);
    try {
      final isDone = await _runDownload(
        cancelToken,
        () => _device.downloadSection(
          section,
          onProgress: (p) => state.sectionProgress(section.id).value = p,
          onCheck: () => state.sectionStatus(section.id).value =
              'midadCheckingDownload'.tr,
          cancelToken: cancelToken,
        ),
      );
      // القسم المرقّى يبقى على اختيار المستخدم.
      if (isNew && state.isSectionLoaded(section.id).value) {
        state.onSectionDownloaded(section.id);
      }
      return isDone;
    } finally {
      state.setSectionDownloading(section.id, false);
      state.resetSectionProgress(section.id);
      state.downloadingSectionId.value = '';
      _cancelTokens.remove(section.id);
    }
  }

  /// يشغّل [download] ويعرض سبب توقفه، ثم يقرأ ما صار على الجهاز.
  Future<bool> _runDownload(
    CancelToken cancelToken,
    Future<void> Function() download,
  ) async {
    state.downloadError.value = '';
    try {
      await download();
      return !cancelToken.isCancelled;
    } catch (e) {
      if (!cancelToken.isCancelled) {
        log('Download failed: $e', name: 'AiSearch');
        state.downloadError.value = switch (e) {
          FileSystemException() => 'midadDownloadNoSpace',
          FormatException() => 'midadDownloadDamaged',
          SearchModelException() => 'midadSearchModelError',
          _ => 'midadDownloadStopped',
        }.tr;
      }
      return false;
    } finally {
      await _refreshDevice();
    }
  }

  /// يرقّي النموذج ثم الأقسام المحمّلة قسمًا قسمًا. يتوقف عند أول تعذّر أو
  /// إلغاء، ويكمل من حيث توقف إن أُعيد.
  Future<void> upgrade() async {
    if (state.isUpgrading.value) return;
    state.isUpgrading.value = true;
    try {
      if (!state.isSharedLoaded.value && !await downloadShared()) return;
      for (final section in state.outdatedSections.toList()) {
        if (!await downloadSection(section)) return;
      }
    } finally {
      state.isUpgrading.value = false;
    }
  }

  void skipUpgrade() => state.skipUpgrade();

  void cancelUpgrade() => cancelDownload(
    state.isSharedDownloading.value
        ? 'shared'
        : state.downloadingSectionId.value,
  );

  /// Cancel a section or shared download
  void cancelDownload(String id) => _cancelTokens[id]?.cancel();

  /// Delete the search model. Sections stay on disk until it is back.
  Future<void> deleteShared() async {
    await _device.deleteModel();
    await _refreshDevice();
    state.clearResults();
  }

  /// Delete a specific section
  Future<void> deleteSection(SearchSection section) async {
    await _device.deleteSection(section);
    await _refreshDevice();
    state.clearResults();
  }

  /// Search across all loaded sections
  Future<void> search(String query) async {
    if (query.trim().isEmpty) {
      state.clearResults();
      return;
    }

    await ensureInitialized();
    if (state.isSearching.value) return;
    state.currentQuery.value = query;

    if (!state.hasAnySectionLoaded) {
      state.errorMessage.value = 'midadNoSectionLoaded'.tr;
      return;
    }

    state.isSearching.value = true;
    state.errorMessage.value = '';
    state.clearResults();

    try {
      final question = DeviceQuestion(query);
      final failedSections = <String>[];
      final found = <String, List<SearchResult>>{};
      state.searchedSections.assignAll(
        SearchSection.all.where((s) => state.isSectionEnabled(s.id)),
      );

      for (final section in state.searchedSections.toList()) {
        try {
          final results = await _device.search(section, question);
          found[section.id] = results;
          log('  ${section.id}: ${results.length} results', name: 'AiSearch');
        } on SearchModelException catch (e, stack) {
          log('Search model failed: $e\n$stack', name: 'AiSearch');
          state.errorMessage.value = 'midadSearchModelError'.tr;
          return;
        } catch (e, stack) {
          failedSections.add(section.title);
          state.searchedSections.remove(section);
          log('[AiSearch] Search failed for ${section.id}: $e');
          log('[AiSearch] Stack: $stack');
        }
      }

      if (failedSections.isNotEmpty) {
        state.errorMessage.value = 'midadSectionsFailed'.trParams({
          'sections': SearchReport.joinNames(failedSections),
        });
      }

      // معًا، فلا يتبدل ترتيب الأقسام أمام القارئ.
      found.forEach(state.setSectionResults);
      state.startStreaming();

      // Auto-save to chat history
      await _saveToHistory(query);
    } catch (e) {
      state.errorMessage.value = 'midadSearchFailed'.tr;
      log('AI Search failed: $e', name: 'AiSearch');
    } finally {
      state.isSearching.value = false;
    }
  }

  /// بديل المساعد عند تعذّر الخوادم: أقرب نصوص كل قسم محمّل على الجهاز.
  /// يعيد null إن لم يُحمَّل قسم أو تعذّر تشغيل البحث.
  Future<DeviceSearchResult?> _searchDeviceBooks(String question) async {
    const perSection = 2;
    await ensureInitialized();
    final sections = SearchSection.all
        .where((section) => state.isSectionLoaded(section.id).value)
        .toList();
    if (sections.isEmpty) return null;
    final searched = <MidadSection>{};
    final found = <SearchSection, List<SearchResult>>{};
    try {
      final deviceQuestion = DeviceQuestion(question);
      for (final section in sections) {
        try {
          found[section] = await _device.search(
            section,
            deviceQuestion,
            limit: perSection,
          );
          searched.add(MidadSection.ofDevice(section.id));
        } on SearchModelException {
          rethrow;
        } catch (e) {
          log('Device search failed for ${section.id}: $e', name: 'AiSearch');
        }
      }
    } catch (e) {
      log('Device search failed: $e', name: 'AiSearch');
    }
    if (searched.isEmpty) return null;
    return (
      searched: searched,
      quotations: [
        for (final section in AiSearchState.nearestFirst(found))
          ...found[section]!.map(QuotationExtractor.fromDevice),
      ],
    );
  }

  // ─── Chat History ──────────────────────────────────────────────

  /// Save current search results to chat history
  Future<void> _saveToHistory(String query) async {
    try {
      final sectionResults = <String, List<SerializableSearchResult>>{};
      for (final section in SearchSection.all) {
        final results = state.allResultsForSection(section.id);
        if (results.isNotEmpty) {
          sectionResults[section.id] = results
              .map((r) => SerializableSearchResult.fromSearchResult(r))
              .toList();
        }
      }
      if (sectionResults.isEmpty) return;

      final now = DateTime.now();
      final entry = ChatHistoryEntry(
        id: '${now.millisecondsSinceEpoch}',
        query: query,
        date: now,
        sectionResults: sectionResults,
      );
      await _chatHistoryService.saveEntry(entry);
    } catch (e) {
      state.errorMessage.value = 'midadHistorySaveFailed'.tr;
      log('[AiSearch] Failed to save history: $e');
    }
  }

  /// Load a chat history entry into the current state.
  /// (تُعرّف لاحقاً مع منطق المساعد — تدعم النوعين semantic و assistant).

  /// Get all history entries
  Future<List<ChatHistoryEntry>> getHistoryEntries() {
    return _chatHistoryService.getEntries();
  }

  /// Delete a single history entry
  Future<void> deleteHistoryEntry(String id) {
    return _chatHistoryService.deleteEntry(id);
  }

  /// Delete all history
  Future<void> deleteAllHistory() {
    return _chatHistoryService.deleteAll();
  }

  void clearSearch() {
    state.searchTextEditing.clear();
    state.clearResults();
    state.errorMessage.value = '';
    state.currentQuery.value = '';
  }

  void loadPosition() {
    try {
      final box = GetStorage();
      floatingMenuPosition = Offset(
        box.read(_keyX) ?? 16,
        box.read(_keyY) ?? 0,
      );
    } catch (_) {}
  }

  void savePosition(Offset offset) {
    try {
      final box = GetStorage();
      box.write(_keyX, offset.dx);
      box.write(_keyY, offset.dy);
    } catch (_) {}
  }

  Future<void> downloadAllSections() async {
    for (final section in state.missingSections) {
      if (!await downloadSection(section)) return;
    }
  }

  // ─── المساعد الذكي (tafsir-mcp) ──────────────────────────────────

  /// يرسل رسالة المستخدم إلى المساعد الموحَّد (tafsir-mcp + alheekmah-mcp).
  ///
  /// المساعد الموحَّد يصنّف السؤال مسبقاً ويختار الأدوات المناسبة من كلا الخادمين.
  Future<void> sendMessage(String query) async {
    final text = query.trim();
    if (text.isEmpty || _isProcessing) return;

    _isProcessing = true;
    final generation = _conversationGeneration;
    _assistantHistoryId ??= DateTime.now().microsecondsSinceEpoch.toString();
    _assistantHistoryTitle ??= text;
    state.addAssistantUserMessage(text);
    state.searchTextEditing.clear();
    state.hasInputText.value = false;

    // اعرض تنويهاً بعد 10 ثوانٍ إن لم تصل الإجابة بعد (البحث في الكتب قد يطول).
    final slowNoticeTimer = Timer(const Duration(seconds: 10), () {
      final ctx = Get.context;
      if (ctx != null && state.isAssistantThinking.value) {
        ctx.showCustomErrorSnackBar(
          'slowAnswerNotice'.tr,
          isDone: false,
          durationInSeconds: 7,
        );
      }
    });

    try {
      await _unifiedOrchestrator.handleUserMessage(
        userText: text,
        state: state,
        isCurrent: () => generation == _conversationGeneration,
      );
      // احفظ المحادثة في السجل بعد اكتمال الإجابة.
      if (generation == _conversationGeneration) {
        await _saveAssistantToHistory();
      }
    } finally {
      slowNoticeTimer.cancel();
      _isProcessing = false;
      if (generation != _conversationGeneration) {
        state.isAssistantThinking.value = false;
      }
    }
  }

  /// يمسح المحادثة/البحث الحالي ويبدأ جلسة جديدة — حسب الوضع النشط.
  ///
  /// - وضع المساعد: يمسح رسائل المساعد.
  /// - وضع البحث المحلي (semantic): يمسح نتائج البحث ويعيد للشاشة الفارغة.
  void clearConversation() {
    if (state.midasMode.value == MidasMode.assistant) {
      _conversationGeneration++;
      _assistantHistoryId = null;
      _assistantHistoryTitle = null;
      state.fullTextCache.clear();
      state.clearAssistantMessages();
      if (_isProcessing) state.isAssistantThinking.value = true;
    } else {
      state.clearResults();
      state.currentQuery.value = '';
    }
    state.searchTextEditing.clear();
    state.hasInputText.value = false;
  }

  /// ينسخ نص إجابة المساعد (مع السؤال المرتبط والاقتباسات) إلى الحافظة ويعرض تأكيداً.
  Future<void> copyAssistantAnswer(
    BuildContext context,
    String answer, [
    String? question,
    List<Quotation> quotations = const [],
  ]) async {
    final text = _formatAnswerForExport(answer, question, quotations);
    await Clipboard.setData(ClipboardData(text: text)).then(
      (_) => context.showCustomErrorSnackBar('copyAnswer'.tr, isDone: true),
    );
  }

  /// يشارك نص إجابة المساعد (مع السؤال المرتبط والاقتباسات) عبر مشاركة النظام.
  Future<void> shareAssistantAnswer(
    String answer, [
    String? question,
    List<Quotation> quotations = const [],
  ]) async {
    final text = _formatAnswerForExport(answer, question, quotations);
    await SharePlus.instance.share(ShareParams(text: text));
  }

  /// ينسّق الإجابة (مع السؤال والاقتباسات) للنسخ/المشاركة — Markdown خام قابل للقراءة.
  ///
  /// الترتيب مطابق لترتيب العرض في الواجهة: السؤال → رسالة البحث → الاقتباسات
  /// (بنفس ترتيبها) → تذييل التطبيق.
  String _formatAnswerForExport(
    String answer,
    String? question, [
    List<Quotation> quotations = const [],
  ]) {
    final buffer = StringBuffer();
    if (question != null && question.trim().isNotEmpty) {
      buffer.writeln('س: $question');
      buffer.writeln();
    }
    buffer.write(answer);
    buffer.writeln();

    // الاقتباسات المنقولة بنفس ترتيب عرضها في الواجهة.
    for (final q in quotations) {
      buffer.writeln();
      buffer.writeln('—');
      buffer.writeln();
      // النسبة التفصيلية (اسم الكتاب + المؤلف) قبل النص المنقول.
      if (q.attribution != null && q.attribution!.trim().isNotEmpty) {
        buffer.writeln('📖 ${q.attribution}');
        buffer.writeln();
      }
      // النص المنقول حرفياً مع حواشيه.
      buffer.writeln(q.text);
      q.footnotes.forEach(buffer.writeln);
      // النوع كتلميح.
      buffer.writeln();
      buffer.writeln('(${q.type.labelKey.tr})');
    }

    buffer.writeln();
    buffer.writeln();
    buffer.write(
      '${'appName'.tr}\n'
      '${ApiConstants.appUrl}',
    );
    return buffer.toString();
  }

  /// يجلب النص الكامل لقطعة من خادم MCP (عبر fetch_passage).
  /// يُستدعى من زر "عرض النص الكامل" في QuotationCard.
  /// يُحدّث الحالة في [state.fullTextCache] أثناء الجلب، وبعد النجاح يُحدّث الاقتباس
  /// في الرسائل حتى ينعكس على النسخ/المشاركة.
  Future<String?> fetchFullPassage(
    QuotationSource source,
    int passageId,
  ) async {
    final generation = _conversationGeneration;
    final key = state.passageKey(source, passageId);
    // عيّن حالة loading.
    state.fullTextCache[key] = 'loading';
    final fullText = await _unifiedOrchestrator.fetchFullPassage(
      source,
      passageId,
    );
    if (generation != _conversationGeneration) return null;
    if (fullText != null && fullText.trim().isNotEmpty) {
      state.fullTextCache[key] = fullText;
      _replaceQuotation(
        (q) => q.passageId == passageId && q.passageSource == source,
        (q) => [q.withFullText(fullText)],
      );
    } else {
      state.fullTextCache[key] = 'failed';
    }
    return fullText;
  }

  /// يجلب الجزء التالي من تفسير طويل ويضعه بعد [quotation] في رسالته.
  Future<void> fetchNextPart(Quotation quotation) async {
    final generation = _conversationGeneration;
    final key = quotation.identity;
    if (state.fullTextCache[key] == 'loading') return;
    state.fullTextCache[key] = 'loading';
    final next = await _unifiedOrchestrator.fetchNextPart(quotation);
    if (generation != _conversationGeneration) return;
    if (next == null) {
      state.fullTextCache[key] = 'failed';
      return;
    }
    state.fullTextCache.remove(key);
    _replaceQuotation((q) => identical(q, quotation), (q) => [q, next]);
  }

  /// يفتح كتاب المكتبة المطابق لاسم المصدر عند صفحته، ويعرض تحميله إن لزم.
  ///
  /// أرقام كتب مصادر البحث ليست أرقام المكتبة، فالمطابقة بالعنوان الكامل
  /// وتُرفض عند الالتباس ([LocalSearchBookResolver]).
  Future<void> openBookPage(String sourceName, int? pageNumber) async {
    final booksCtrl = BooksController.instance;
    if (booksCtrl.state.booksInfo.isEmpty) await booksCtrl.fetchBooks();
    final match = LocalSearchBookResolver.resolve(
      sourceName,
      booksCtrl.state.booksInfo,
    );
    if (match == null ||
        pageNumber == null ||
        pageNumber < 1 ||
        (match.book.pageTotal > 0 && pageNumber > match.book.pageTotal)) {
      Get.snackbar(
        'midadBookUnavailable'.tr,
        'midadBookUnavailableDesc'.tr,
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    if (booksCtrl.isBookDownloaded(match.book.bookNumber)) {
      booksCtrl.moveToBookPageByNumber(pageNumber - 1, match.book.bookNumber);
    } else {
      _showBookDownloadDialog(match, pageNumber);
    }
  }

  /// يعرض تحميل الكتاب ثم يفتحه عند اكتماله ما دام الحوار مفتوحاً.
  void _showBookDownloadDialog(LocalSearchBookMatch match, int pageNumber) {
    final context = Get.context;
    if (context == null) return;
    final booksCtrl = BooksController.instance;
    final book = match.book;
    final bookNumber = book.bookNumber;
    Worker? downloadedWorker;
    var dialogOpen = true;

    void openDownloadedBook() {
      if (!dialogOpen || !booksCtrl.isBookDownloaded(bookNumber)) return;
      downloadedWorker?.dispose();
      dialogOpen = false;
      Get.back();
      booksCtrl.moveToBookPageByNumber(pageNumber - 1, bookNumber);
    }

    Get.dialog(
      Obx(
        () => Dialog(
          backgroundColor: context.theme.colorScheme.primaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TitleWidget(title: book.bookFullName, horizontalPadding: 0.0),
                const Gap(12),
                Text(
                  'please_download_book_first'.tr,
                  style: AppTextStyles.titleMedium(
                    fontSize: 14,
                    color: context.theme.colorScheme.inversePrimary.withValues(
                      alpha: 0.6,
                    ),
                  ),
                ),
                const Gap(16),
                // Download button + progress bar
                Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: ContainerButton(
                        onPressed:
                            booksCtrl.state.downloading[bookNumber] == true
                            ? () {}
                            : () async {
                                downloadedWorker?.dispose();
                                downloadedWorker = ever(
                                  booksCtrl.state.downloaded,
                                  (_) => openDownloadedBook(),
                                );
                                await booksCtrl.downloadBook(
                                  bookNumber,
                                  book.bookType,
                                  match.collection.bookUrlType,
                                );
                                openDownloadedBook();
                              },
                        height: 44,
                        width: Get.width,
                        verticalPadding: 0.0,
                        horizontalPadding: 0.0,
                        isTitleCentered: true,
                        progressBackgroundColor: context
                            .theme
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.2),
                        progressColor: context.theme.colorScheme.primary,
                        svgPath: SvgPath.svgAudioDownload,
                        backgroundColor: context.theme.colorScheme.surface,
                        svgColor: context.theme.colorScheme.secondaryContainer,
                        downloadProgress:
                            '${booksCtrl.state.downloadProgress[bookNumber] ?? 0}',
                        isDownloading:
                            booksCtrl.state.downloading[bookNumber] == true,
                        title: booksCtrl.state.downloading[bookNumber] == true
                            ? 'downloading'.tr
                            : 'download'.tr,
                      ),
                    ),
                  ],
                ),
                const Gap(16),
                TextButton(
                  onPressed: () => Get.back(),
                  child: Text('cancel'.tr, style: AppTextStyles.titleSmall()),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      dialogOpen = false;
      downloadedWorker?.dispose();
    });
  }

  /// يرسل تقييم [message] ويحفظه معها. [question] نص السؤال، ولا يُمرَّر إلا
  /// إن وافق المستخدم على إرساله.
  Future<void> rateAnswer(
    ChatMessage message, {
    required bool isHelpful,
    String? question,
  }) async {
    if (message.isHelpful != null) return;
    final rated = message.withRating(isHelpful);
    // يظهر الاختيار فوراً ويُلغى إن فشل الإرسال.
    if (!_replaceMessage(message, rated)) return;
    var isSent = true;
    try {
      await _llm.sendFeedback(
        isHelpful: isHelpful,
        tools: {for (final q in message.quotations) ?q.toolName}.toList(),
        question: question,
      );
      await _saveAssistantToHistory();
    } on LlmException catch (e) {
      log('Feedback failed: $e', name: 'AiSearch');
      isSent = false;
      _replaceMessage(rated, message);
    }
    Get.context?.showCustomErrorSnackBar(
      (isSent ? 'midadFeedbackSent' : 'midadFeedbackFailed').tr,
      isDone: isSent,
    );
  }

  bool _replaceMessage(ChatMessage message, ChatMessage replacement) {
    final index = state.assistantMessages.indexWhere(
      (m) => identical(m, message),
    );
    if (index >= 0) state.assistantMessages[index] = replacement;
    return index >= 0;
  }

  /// يستبدل اقتباساً في رسائل المحادثة، لينعكس ما جُلب على العرض والنسخ
  /// والمشاركة والسجل.
  void _replaceQuotation(
    bool Function(Quotation) matches,
    List<Quotation> Function(Quotation) replacement,
  ) {
    final messages = state.assistantMessages;
    for (var i = 0; i < messages.length; i++) {
      final message = messages[i];
      if (!message.quotations.any(matches)) continue;
      messages[i] = message.withQuotations([
        for (final q in message.quotations)
          if (matches(q)) ...replacement(q) else q,
      ]);
    }
  }

  /// يحفظ محادثة المساعد الحالية في السجل.
  Future<void> _saveAssistantToHistory() async {
    try {
      if (state.assistantMessages.isEmpty) return;
      final now = DateTime.now();
      final entry = ChatHistoryEntry(
        id: _assistantHistoryId!,
        query: _assistantHistoryTitle!,
        date: now,
        type: ChatHistoryType.assistant,
        sectionResults: const {},
        messages: state.assistantMessages.toList(),
      );
      await _chatHistoryService.saveEntry(entry);
    } catch (e) {
      state.assistantError.value = 'midadHistorySaveFailed'.tr;
      log('[AiSearch] Failed to save assistant history: $e');
    }
  }

  /// يحمّل محادثة مساعد سابقة من السجل إلى الواجهة.
  void loadAssistantFromHistory(ChatHistoryEntry entry) {
    _conversationGeneration++;
    _assistantHistoryId = entry.id;
    _assistantHistoryTitle = entry.query;
    state.fullTextCache.clear();
    state.searchTextEditing.clear();
    state.hasInputText.value = false;
    state.clearAssistantMessages();
    if (_isProcessing) state.isAssistantThinking.value = true;
    for (final msg in entry.messages) {
      state.assistantMessages.add(msg);
    }
    state.midasMode.value = MidasMode.assistant;
  }

  /// يحمّل سجل محادثات سابق (يفرّع حسب النوع).
  void loadFromHistory(ChatHistoryEntry entry) {
    if (entry.type == ChatHistoryType.assistant) {
      loadAssistantFromHistory(entry);
      return;
    }
    // Ignore any assistant request still running while changing history.
    _conversationGeneration++;
    _assistantHistoryId = null;
    _assistantHistoryTitle = null;
    state.fullTextCache.clear();
    // البحث الدلالي (السلوك الأصلي).
    state.searchTextEditing.text = entry.query;
    state.clearResults();

    for (final section in SearchSection.all) {
      final savedResults = entry.sectionResults[section.id];
      if (savedResults != null && savedResults.isNotEmpty) {
        final results = savedResults.map((r) => r.toSearchResult()).toList();
        state.setSectionResults(section.id, results);
      }
    }

    state.introStreamed.value = true;
    state.allResultsReady.value = true;
    state._markNewCardsCompleted();
    state.midasMode.value = MidasMode.semantic;
  }

  @override
  void onClose() {
    _conversationGeneration++;
    state.searchTextEditing.removeListener(_syncInputText);
    state.searchTextEditing.dispose();
    assistantScrollController.dispose();
    super.onClose();
  }
}
