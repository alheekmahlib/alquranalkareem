part of '../ai_search.dart';

class AiSearchController extends GetxController {
  AiSearchController({LlmService? llm}) : _llm = llm ?? LlmService();

  static AiSearchController get instance =>
      GetInstance().putOrFind(() => AiSearchController());

  final state = AiSearchState();
  final _searchService = VectorSearchService();
  final _downloadService = ModelDownloadService();
  final _embeddingService = EmbeddingService();
  final _bm25Service = BM25Service();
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
      // Load persisted enabled sections
      state.loadEnabledSections();

      // Check shared model exists
      final sharedDownloaded = await _downloadService.isSharedDownloaded();
      state.isSharedLoaded.value = sharedDownloaded;
      log('[AiSearch] Shared downloaded: $sharedDownloaded');

      // Check which sections exist on disk (NO loading into memory)
      bool hadSavedPrefs = state.enabledSections.isNotEmpty;
      for (final section in SearchSection.all) {
        final downloaded = await _downloadService.isSectionDownloaded(section);
        final hasBinary = await _searchService.hasBinary(section.id);
        final isReady = downloaded && hasBinary;
        state.setSectionLoaded(section.id, isReady);
        // First time (no saved prefs): auto-enable all downloaded sections
        if (!hadSavedPrefs && isReady) {
          state.enabledSections.add(section.id);
        }
        log(
          '[AiSearch] ${section.id} on disk: $downloaded, binary: $hasBinary',
        );
      }
      state.saveEnabledSections();

      // DO NOT load anything into memory here — everything is lazy.
      // ONNX model, metadata, and BM25 are loaded only when search is performed.
    } catch (e) {
      log('[AiSearch] _initCheck error: $e');
    } finally {
      isInitialized.value = true;
      log('[AiSearch] Init complete (lazy — nothing loaded yet)');
      for (final s in SearchSection.all) {
        log('[AiSearch] ${s.id}: state=${state.isSectionLoaded(s.id).value}');
      }
    }
  }

  /// Download shared model files
  /// [onExternalProgress] / [onExternalStatus] let callers (e.g. downloadSection)
  /// pipe the shared progress into the section card UI.
  Future<void> downloadShared({
    void Function(double progress)? onExternalProgress,
    void Function(String status)? onExternalStatus,
  }) async {
    final cancelToken = CancelToken();
    _cancelTokens['shared'] = cancelToken;

    state.isSharedDownloading.value = true;
    state.isSharedLoaded.value = false;

    try {
      await _downloadService.downloadShared(
        onProgress: (p) {
          state.sharedProgress.value = p;
          onExternalProgress?.call(p);
        },
        onStatus: (s) {
          state.sharedStatus.value = s;
          onExternalStatus?.call(s);
          log('Shared: $s', name: 'AiSearch');
        },
        cancelToken: cancelToken,
      );
      await _embeddingService.init();
      state.isSharedLoaded.value = true;
    } catch (e) {
      if (!cancelToken.isCancelled) {
        log('Shared download failed: $e', name: 'AiSearch');
      }
    } finally {
      state.isSharedDownloading.value = false;
      _cancelTokens.remove('shared');
    }
  }

  /// Download a specific section
  Future<void> downloadSection(SearchSection section) async {
    // Prevent starting a new download if previous one is still running
    if (_cancelTokens.containsKey(section.id)) return;

    // Set UI state FIRST so the card shows progress immediately
    state.resetSectionProgress(section.id);
    state.setSectionDownloading(section.id, true);
    state.downloadingSectionId.value = section.id;

    // Shared model must be downloaded before any section
    if (!state.isSharedLoaded.value) {
      state.setSectionDownloading(section.id, false);
      state.downloadingSectionId.value = '';
      return;
    }

    final cancelToken = CancelToken();
    _cancelTokens[section.id] = cancelToken;

    try {
      await _downloadService.downloadSection(
        section,
        onProgress: (p) => state.sectionProgress(section.id).value = p,
        onStatus: (s) => state.sectionStatus(section.id).value = s,
        cancelToken: cancelToken,
      );

      // Load the newly downloaded section (metadata only — conversion already done)
      await _searchService.loadSection(section.id);
      state.setSectionLoaded(section.id, true);
      state.onSectionDownloaded(section.id);

      log('Downloaded & loaded: ${section.titleAr}', name: 'AiSearch');
    } catch (e) {
      if (cancelToken.isCancelled) {
        log('Download cancelled: ${section.titleAr}', name: 'AiSearch');
      } else {
        log('Download failed for ${section.id}: $e', name: 'AiSearch');
      }
    } finally {
      state.setSectionDownloading(section.id, false);
      state.resetSectionProgress(section.id);
      state.downloadingSectionId.value = '';
      _cancelTokens.remove(section.id);
    }
  }

  /// Cancel a section or shared download
  void cancelDownload(String id) {
    _cancelTokens[id]?.cancel();
    if (id == 'shared') {
      state.isSharedDownloading.value = false;
      state.sharedProgress.value = 0;
      state.sharedStatus.value = '';
    } else {
      state.setSectionDownloading(id, false);
      state.resetSectionProgress(id);
    }
    state.downloadingSectionId.value = '';
  }

  /// Delete shared files only
  Future<void> deleteShared() async {
    await _downloadService.deleteShared();
    state.isSharedLoaded.value = false;
    // Also unload all sections since they depend on shared
    for (final section in SearchSection.all) {
      _searchService.unloadSection(section.id);
      _bm25Service.unloadSection(section.id);
      state.setSectionLoaded(section.id, false);
    }
    state.clearResults();
  }

  /// Delete a specific section
  Future<void> deleteSection(SearchSection section) async {
    _searchService.unloadSection(section.id);
    _bm25Service.unloadSection(section.id);
    await _downloadService.deleteSection(section);
    state.setSectionLoaded(section.id, false);
    state.clearResults();
  }

  /// Delete all data
  Future<void> deleteAll() async {
    for (final section in SearchSection.all) {
      _searchService.unloadSection(section.id);
      _bm25Service.unloadSection(section.id);
    }
    await _downloadService.deleteAll();
    for (final section in SearchSection.all) {
      state.setSectionLoaded(section.id, false);
    }
    state.isSharedLoaded.value = false;
    state.clearResults();
  }

  /// Get downloaded size
  Future<int> getDownloadedSize() => _downloadService.getDownloadedSize();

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
      // Lazy init: load ONNX model only when first search is performed.
      // init() returns without being ready when the runtime rejects the model.
      final List<double> embedding;
      try {
        await _embeddingService.init();
        embedding = await _embeddingService.embed(query);
      } catch (e, stack) {
        log('Embedding failed: $e\n$stack', name: 'AiSearch');
        state.errorMessage.value = 'midadSearchModelError'.tr;
        return;
      }

      final failedSections = <String>[];

      // Search each enabled section — load ONE at a time, unload after search
      // This keeps peak memory low: ONNX (130MB) + 1 section metadata only
      for (final section in SearchSection.all) {
        if (!state.isSectionEnabled(section.id)) continue;
        if (!state.isSectionLoaded(section.id).value) continue;

        state.searchingCategory.value = section.id;
        try {
          final results = await _searchSection(section, query, embedding);
          state.setSectionResults(section.id, results);
          log(
            '  ${section.titleAr}: ${results.length} results',
            name: 'AiSearch',
          );
        } catch (e, stack) {
          failedSections.add(section.titleAr);
          log('[AiSearch] Search failed for ${section.id}: $e');
          log('[AiSearch] Stack: $stack');
        }
      }

      if (failedSections.isNotEmpty) {
        state.errorMessage.value = 'midadSectionsFailed'.trParams({
          'sections': SearchReport.joinNames(failedSections),
        });
      }

      state.searchingCategory.value = '';
      state.startStreaming();

      // Auto-save to chat history
      await _saveToHistory(query);
    } catch (e) {
      state.errorMessage.value = 'midadSearchFailed'.tr;
      log('AI Search failed: $e', name: 'AiSearch');
    } finally {
      state.searchingCategory.value = '';
      state.isSearching.value = false;
    }
  }

  Future<void> _lastSectionSearch = Future.value();

  /// يبحث في قسم محمّل على الجهاز ثم يفرّغه من الذاكرة.
  ///
  /// الأقسام كبيرة، فلا يُحمَّل قسمان معاً ولو طلبهما البحث الدلالي والمساعد
  /// في وقت واحد.
  Future<List<SearchResult>> _searchSection(
    SearchSection section,
    String query,
    List<double> embedding, {
    int topK = 15,
  }) {
    final search = _lastSectionSearch.then((_) async {
      final id = section.id;
      try {
        await _searchService.loadSection(id);
        // BM25 for small sections only
        const bm25Threshold = 10000;
        if (_searchService.sectionChunkCount(id) <= bm25Threshold) {
          try {
            await _bm25Service.loadSection(id);
          } catch (e) {
            log('BM25 load failed for $id: $e', name: 'AiSearch');
          }
        }
        if (_bm25Service.sectionDocCount(id) == 0) {
          return await _searchService.searchSection(id, embedding, topK: topK);
        }
        return await _searchService.hybridSearchSection(
          id,
          embedding,
          _bm25Service.normalize(_bm25Service.score(id, query)),
          topK: topK,
        );
      } finally {
        _searchService.unloadSection(id);
        _bm25Service.unloadSection(id);
      }
    });
    _lastSectionSearch = search.then((_) {}, onError: (_) {});
    return search;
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
    final quotations = <Quotation>[];
    try {
      await _embeddingService.init();
      final embedding = await _embeddingService.embed(question);
      for (final section in sections) {
        try {
          final results = await _searchSection(
            section,
            question,
            embedding,
            topK: perSection,
          );
          searched.add(MidadSection.ofDevice(section.id));
          quotations.addAll(results.map(QuotationExtractor.fromDevice));
        } catch (e) {
          log('Device search failed for ${section.id}: $e', name: 'AiSearch');
        }
      }
    } catch (e) {
      log('Device search failed: $e', name: 'AiSearch');
    }
    if (searched.isEmpty) return null;
    return (searched: searched, quotations: quotations);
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

  void downloadAllSections(AiSearchController ctrl) async {
    for (final section in SearchSection.all) {
      if (!ctrl.state.isSectionLoaded(section.id).value) {
        try {
          await ctrl.downloadSection(section);
        } catch (e) {
          log('[AiSearch] Download all failed at ${section.id}: $e');
        }
      }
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
