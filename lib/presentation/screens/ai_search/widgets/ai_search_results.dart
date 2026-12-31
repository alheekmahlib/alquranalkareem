part of '../ai_search.dart';

class AiSearchResults extends StatelessWidget {
  AiSearchResults({super.key});

  final ctrl = AiSearchController.instance;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        // أنهِ الجولة قبل مغادرة الشاشة حتى لا تبقى فوق أهداف غائبة.
        if (didPop) AppTour.instance.closeTourIfRunning();
      },
      child: Scaffold(
        backgroundColor: context.theme.colorScheme.primary,
        appBar: AppBarWidget(
          isTitled: false,
          isFontSize: false,
          searchButton: _buildAppBarActions(context),
          isNotifi: false,
          isBooks: false,
          isBackToHome: true,
          arrowBackColor: context.theme.canvasColor,
          color: Colors.transparent,
        ),
        body: SafeArea(
          child: Stack(
            children: [
              Center(
                child: Obx(() {
                  // بدّل المحتوى بحسب الوضع النشط.
                  if (ctrl.state.midasMode.value == MidasMode.assistant) {
                    return _buildAssistantMode(context);
                  }
                  return _buildSemanticMode(context);
                }),
              ),
              // يشغّل جولتي مداد تلقائياً أول مرة بعد اكتمال تهيئة الشاشة
              // — المنطق في AiSearchController._watchMidadTourStart.
            ],
          ),
        ),
      ),
    );
  }

  /// أزرار الـ AppBar: تبديل الوضع + محادثة جديدة (مساعد) + سجل المحادثة.
  Widget _buildAppBarActions(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // زر تبديل الوضع (دلالي ↔ مساعد).
        Obx(() {
          final isAssistant = ctrl.state.midasMode.value == MidasMode.assistant;
          return CustomButton(
            key: MidadTourKeys.modeToggle,
            // tooltip: isAssistant ? 'semanticMode'.tr : 'assistantMode'.tr,
            onPressed: () {
              ctrl.state.midasMode.value = isAssistant
                  ? MidasMode.semantic
                  : MidasMode.assistant;
            },
            isCustomSvgColor: true,
            svgColor: context.theme.canvasColor,
            svgPath: isAssistant
                ? SvgPath.svgHomeOffline
                : SvgPath.svgHomeAiMcp,
          );
        }),
        const Gap(6),
        // زر "محادثة جديدة".
        CustomButton(
          key: MidadTourKeys.newChat,
          onPressed: () => ctrl.clearConversation(),
          isCustomSvgColor: true,
          svgPath: SvgPath.svgHomeNewChat,
          svgColor: context.theme.canvasColor,
        ),
        const Gap(6),
        // سجل المحادثة — يظهر في الوضعين (موحّد).
        CustomButton(
          key: MidadTourKeys.history,
          // tooltip: 'newChat'.tr,
          onPressed: () => customBottomSheet(const ChatHistorySheet()),
          isCustomSvgColor: true,
          svgPath: SvgPath.svgHomeHistory,
          svgColor: context.theme.canvasColor,
        ),
        const Gap(8),
      ],
    );
  }

  /// وضع البحث الدلالي (الموجود سابقاً) — يحافظ على كل سلوكه.
  Widget _buildSemanticMode(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Column(
          children: [
            _buildUpgradeOffer(),
            Expanded(child: Center(child: _buildContent(context, ctrl))),
            Obx(() {
              // شريط الإدخال يظهر فقط عند تحميل قسم محلي.
              if (!ctrl.state.hasAnySectionLoaded) {
                return const SizedBox.shrink();
              }
              return Align(
                alignment: Alignment.bottomCenter,
                child: InputBarWidget(),
              );
            }),
          ],
        ),
        FloatingMenuWidget(ctrl: ctrl),
      ],
    );
  }

  Widget _buildUpgradeOffer() {
    return Obx(() {
      if (!ctrl.state.isUpgradeOffered) return const SizedBox.shrink();
      return ConstrainedBox(
        // لوحة المفاتيح والخط المكبّر لا يتركان لها إلا بعض الشاشة، فتُمرَّر.
        constraints: BoxConstraints(maxHeight: Get.height * 0.4),
        child: SingleChildScrollView(
          // تحت مقبض القائمة العائمة في موضعه الأول.
          padding: const EdgeInsets.fromLTRB(16, 48, 16, 0),
          child: Column(
            children: [
              UpgradeCard(ctrl: ctrl, canSkip: true),
              DownloadErrorText(state: ctrl.state),
            ],
          ),
        ),
      );
    });
  }

  /// وضع المساعد الموحَّد — يجمع القرآن وعلومه والأقسام الشرعية.
  Widget _buildAssistantMode(BuildContext context) {
    return Obx(() {
      final controller = ConnectionController.instance;
      if (!ctrl.state.canAsk(isOnline: controller.isOnline)) {
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const IconWidget(isOnlineMode: true),
            const Gap(8),
            Text(
              'noInternet'.tr,
              style: AppTextStyles.titleMedium(
                fontSize: 22,
                color: context.theme.colorScheme.surface,
              ),
              textAlign: TextAlign.center,
            ),
            customLottie(LottieConstants.assetsLottieNoInternet, width: 90.0),
          ],
        );
      }
      return Column(
        children: [
          Expanded(child: UnifiedAssistantView()),
          Align(alignment: Alignment.bottomCenter, child: InputBarWidget()),
        ],
      );
    });
  }

  Widget _buildContent(BuildContext context, AiSearchController ctrl) {
    // Show loading while initializing
    if (!ctrl.isInitialized.value) {
      return _buildInitializing(context, ctrl);
    }

    if (!ctrl.state.hasAnySectionLoaded) {
      return _buildSectionDownloadPrompt(context, ctrl);
    }

    if (ctrl.state.isLoading.value) {
      return const Center(child: CircularProgressIndicator());
    }

    final hasResults = ctrl.state.hasAnyResult;

    final error = ctrl.state.errorMessage.value;
    Widget content;
    if (!ctrl.state.isSearching.value && !hasResults) {
      content = ctrl.state.currentQuery.value.isNotEmpty && error.isEmpty
          ? NothingFound(state: ctrl.state)
          : _buildEmptyState(context, ctrl);
    } else {
      content = SearchResultsList(ctrl: ctrl);
    }
    if (error.isEmpty) return content;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(error, textAlign: TextAlign.center),
        ),
        Expanded(child: content),
      ],
    );
  }

  /// Empty state
  Widget _buildEmptyState(BuildContext context, AiSearchController ctrl) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: .min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Column(
              children: [
                const IconWidget(),
                Text(
                  'startSearchPrompt'.tr,
                  style: AppTextStyles.titleMedium(
                    fontSize: 16,
                    color: context.theme.colorScheme.surface,
                  ),
                ),
                const Gap(32),
                Wrap(
                  key: MidadTourKeys.suggestionChips,
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    'ما فضل صلاة الليل؟',
                    'أحكام الزكاة',
                    'أدلة على وجود الله',
                    'كيفية الوضوء',
                    'فضل سورة البقرة',
                  ].map((s) => _SuggestedSearch(s, ctrl: ctrl)).toList(),
                ),
                const Gap(32),
              ],
            ),
          ),
          const MidadNoteWidget(),
        ],
      ),
    );
  }

  /// Section download prompt — welcome screen
  Widget _buildSectionDownloadPrompt(
    BuildContext context,
    AiSearchController ctrl,
  ) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Icon
            const SizedBox().customSvg(SvgPath.svgHomeMidadIcon, height: 70),
            const Gap(12),
            // Title
            Text(
              'midadWelcome'.tr,
              style: AppTextStyles.titleMedium(
                fontSize: 12,
                color: context.theme.colorScheme.surface,
              ),
              textAlign: TextAlign.center,
            ),
            const Gap(8),
            // Description
            Text(
              'midadWelcomeDesc'.tr,
              style: AppTextStyles.titleMedium(
                fontSize: 14,
                color: context.theme.colorScheme.surface.withValues(alpha: 0.7),
              ),
              textAlign: TextAlign.center,
            ),
            const Gap(20),
            // Instruction
            Text(
              'midadSelectSections'.tr,
              style: AppTextStyles.titleMedium(
                fontSize: 14,
                color: context.theme.colorScheme.surface.withValues(alpha: 0.9),
              ),
              textAlign: TextAlign.center,
            ),
            const Gap(16),
            // Shared files card (must download first)
            if (!ctrl.state.isSharedLoaded.value)
              SharedDownloadCard(
                // هدف جولة التحميل: القلب بلا الهامش الخارجي.
                cardKey: MidadTourKeys.sharedCard,
                onDownload: () => ctrl.downloadShared(),
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: context.theme.colorScheme.surface.withValues(
                        alpha: 0.6,
                      ),
                    ),
                    const Gap(8),
                    Text(
                      'sharedFilesReady'.tr,
                      style: AppTextStyles.titleMedium(
                        fontSize: 13,
                        color: context.theme.colorScheme.surface.withValues(
                          alpha: 0.6,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (!ctrl.state.isSharedLoaded.value)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  'sharedFilesRequired'.tr,
                  style: AppTextStyles.titleMedium(
                    fontSize: 12,
                    color: context.theme.colorScheme.error.withValues(
                      alpha: 0.7,
                    ),
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            DownloadErrorText(state: ctrl.state),
            // Section cards
            ...ctrl.state.listedSections.map(
              (section) => SectionDownloadCard(
                // هدف جولة التحميل على البطاقة الأولى وحدها.
                cardKey: identical(section, ctrl.state.listedSections.first)
                    ? MidadTourKeys.sectionCard
                    : null,
                section: section,
                onDownload: () => ctrl.downloadSection(section),
              ),
            ),
            const Gap(12),
            // Download all button
            Obx(() {
              if (!ctrl.state.isSharedLoaded.value)
                return const SizedBox.shrink();
              if (ctrl.state.missingSections.isEmpty) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4.0),
                child: SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    onPressed: ctrl.downloadAllSections,
                    icon: Icon(
                      Icons.download_rounded,
                      size: 18,
                      color: context.theme.colorScheme.surface.withValues(
                        alpha: 0.8,
                      ),
                    ),
                    label: Text(
                      'downloadAll'.tr,
                      style: AppTextStyles.titleMedium(
                        fontSize: 14,
                        color: context.theme.colorScheme.surface.withValues(
                          alpha: 0.8,
                        ),
                      ),
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(
                          color: context.theme.colorScheme.surface.withValues(
                            alpha: 0.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
            const Gap(16),
            // Hint text
            Text(
              'midadLaterHint'.tr,
              style: AppTextStyles.titleMedium(
                fontSize: 12,
                color: context.theme.colorScheme.surface.withValues(alpha: 0.4),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  /// Initializing indicator (shown while loading model + sections)
  Widget _buildInitializing(BuildContext context, AiSearchController ctrl) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox().customSvg(SvgPath.svgHomeMidadIcon, height: 70),
          const Gap(24),
          customLottie(LottieConstants.assetsLottieSplashLoading, width: 60.0),
          const Gap(16),
          Text(
            'initializingMidad'.tr,
            style: AppTextStyles.titleMedium(
              fontSize: 15,
              color: context.theme.colorScheme.surface,
            ),
          ),
          const Gap(8),
          Text(
            'initializingMidadDesc'.tr,
            style: AppTextStyles.titleMedium(
              fontSize: 13,
              color: context.theme.colorScheme.surface.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }
}
