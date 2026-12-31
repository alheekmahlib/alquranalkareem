part of '../ai_search.dart';

/// السؤال ثم أين بُحث ثم نتائج كل قسم، وأقربها إلى السؤال أولًا.
///
/// ```dart
/// SearchResultsList(ctrl: AiSearchController.instance)
/// ```
class SearchResultsList extends StatelessWidget {
  const SearchResultsList({super.key, required this.ctrl});

  final AiSearchController ctrl;

  // القائمة نفسها تتابع الحالة، فـ`Obx` في الأب لا يرى ما يُقرأ هنا.
  @override
  Widget build(BuildContext context) => Obx(() => _buildList(context));

  Widget _buildList(BuildContext context) {
    final query = ctrl.state.searchTextEditing.text.trim().isEmpty
        ? ctrl.state.currentQuery.value
        : ctrl.state.searchTextEditing.text.trim();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: SelectionArea(
        child: ListView(
          padding: const EdgeInsets.only(top: 16, bottom: 16),
          children: [
            const IconWidget(),
            // User query bubble
            if (query.isNotEmpty) _buildUserQuery(context, query),
            const Gap(12),

            // Streaming intro text (ChatGPT-style)
            if (!ctrl.state.introStreamed.value)
              _buildStreamingIntro(context, query)
            else if (ctrl.state.isSearching.value)
              _buildSearchingIndicator(
                context,
                'midadSearchingIn'.trParams({
                  'sections': ctrl.state.searchedNames,
                }),
              )
            else if (ctrl.state.searchedSections.isNotEmpty)
              _buildSearchedText(context),

            const Gap(16),

            // Results per section — after intro streaming completes
            if (ctrl.state.introStreamed.value)
              for (final section in ctrl.state.foundSections)
                _CategorySection(
                  title: '${'from'.tr} ${section.title}',
                  results: ctrl.state.sectionResults(section.id),
                  sectionId: section.id,
                  query: query,
                  hasMore: ctrl.state.hasMore(section.id),
                  remainingCount: ctrl.state.remainingCount(section.id),
                  totalCount: ctrl.state.totalCount(section.id),
                  onShowMore: () => ctrl.state.showMore(section.id),
                ),

            // Follow-up suggestions
            if (ctrl.state.allResultsReady.value) ...[
              const Gap(16),
              _buildFollowUpSuggestions(context, query),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUserQuery(BuildContext context, String query) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(right: 16, left: 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: context.theme.colorScheme.surface.withValues(alpha: 0.08),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomRight: Radius.circular(4),
            bottomLeft: Radius.circular(16),
          ),
        ),
        child: Text(
          query,
          style: AppTextStyles.titleMedium(
            fontSize: 15,
            height: 1.4,
            color: context.theme.colorScheme.surface,
          ),
        ),
      ),
    );
  }

  Widget _buildSearchingIndicator(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: context.theme.colorScheme.surface.withValues(alpha: 0.3),
            ),
          ),
          const Gap(10),
          Text(
            text,
            style: TextStyle(
              fontSize: 13,
              color: context.theme.colorScheme.surface.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFollowUpSuggestions(BuildContext context, String query) {
    final suggestions = _generateFollowUpSuggestions(query);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: suggestions
            .map((s) => _SuggestedSearch(s, ctrl: ctrl, withArrow: true))
            .toList(),
      ),
    );
  }

  /// Generate dynamic follow-up suggestions based on query type
  List<String> _generateFollowUpSuggestions(String query) {
    final lower = query.trim().toLowerCase();
    final topic = _extractTopic(query.trim());

    // --- فضائل وأعمال ---
    if (_matchesAny(lower, ['فضل', 'فضلها', 'فوائد', 'ثواب', 'أجر', 'فائدة'])) {
      return ['أحاديث عن $topic', '$topic في القرآن الكريم', 'كيفية $topic'];
    }

    // --- أحكام وفقه ---
    if (_matchesAny(lower, [
      'أحكام',
      'حكم',
      'كيف',
      'كيفية',
      'شروط',
      'واجب',
      'سنة',
      'مستحب',
      'مكروه',
      'حرام',
      'حلال',
    ])) {
      return ['أدلة $topic من السنة', '$topic في القرآن الكريم', 'شروط $topic'];
    }

    // --- عقيدة ---
    if (_matchesAny(lower, [
      'عقيدة',
      'توحيد',
      'إيمان',
      'إله',
      'الله',
      'قدر',
      'قضاء',
      'يوم القيامة',
      'جنة',
      'نار',
    ])) {
      return [
        'أدلة $topic من القرآن',
        'أحاديث عن $topic',
        '$topic عند أهل السنة',
      ];
    }

    // --- سيرة ---
    if (_matchesAny(lower, [
      'غزوة',
      'سيرة',
      'النبي',
      'الرسول',
      'صحابي',
      'معركة',
      'فتح',
      'هجرة',
    ])) {
      return ['الدروس المستفادة من $topic', 'أحداث $topic', 'أحاديث عن $topic'];
    }

    // --- تفسير ---
    if (_matchesAny(lower, ['تفسير', 'معنى', 'آية', 'سورة', 'تأويل'])) {
      return ['أسباب نزول $topic', '$topic في كتب التفسير', 'فضل $topic'];
    }

    // --- أدلة ---
    if (_matchesAny(lower, ['أدلة', 'دليل', 'برهان', 'حجة'])) {
      return [
        'أحاديث عن $topic',
        '$topic في القرآن الكريم',
        'أقوال العلماء في $topic',
      ];
    }

    // --- حديث ---
    if (_matchesAny(lower, [
      'حديث',
      'أحاديث',
      'رواه',
      'البخاري',
      'مسلم',
      'سند',
    ])) {
      return ['درجة حديث $topic', 'شرح $topic', '$topic في كتب السنة'];
    }

    // --- مقارنة ---
    if (_matchesAny(lower, ['فرق', 'مقارنة', 'أيهما', 'أفضل', 'الصحيح'])) {
      return [
        'أدلة $topic',
        'أقوال العلماء في $topic',
        '$topic في القرآن والسنة',
      ];
    }

    // --- افتراضي ---
    return [
      'أحاديث عن $topic',
      '$topic في القرآن الكريم',
      'أقوال العلماء في $topic',
    ];
  }

  /// Extract the core topic from a query by removing question words/prefixes
  String _extractTopic(String query) {
    var topic = query.trim();

    // Remove common question prefixes
    final prefixes = [
      'ما ',
      'ما هي ',
      'ما هو ',
      'ماذا ',
      'هل ',
      'كيف ',
      'كيفية ',
      'لماذا ',
      'لما ',
      'أين ',
      'متى ',
      'من ',
      'كم ',
      'أحكام ',
      'حكم ',
      'فضل ',
      'فوائد ',
      'فائدة ',
      'أدلة على ',
      'أدلة ',
      'دليل على ',
      'دليل ',
      'تفسير ',
      'معنى ',
      'شروط ',
      'أسباب ',
    ];

    for (final prefix in prefixes) {
      if (topic.startsWith(prefix)) {
        topic = topic.substring(prefix.length);
        break; // Only strip the first matching prefix
      }
    }

    // Remove trailing question mark
    if (topic.endsWith('؟') || topic.endsWith('?')) {
      topic = topic.substring(0, topic.length - 1);
    }

    return topic.trim();
  }

  /// Check if text contains any of the keywords
  bool _matchesAny(String text, List<String> keywords) {
    for (final kw in keywords) {
      if (text.contains(kw)) return true;
    }
    return false;
  }

  /// ChatGPT-style streaming intro text
  Widget _buildStreamingIntro(BuildContext context, String query) {
    final introText = 'midadSearchIntro'.trParams({
      'query': query,
      'sections': ctrl.state.searchedNames,
    });

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: StreamingTextMarkdown(
          text: introText,
          wordByWord: true,
          chunkSize: 1,
          // fadeInEnabled: true,
          styleSheet: AppTextStyles.titleMedium(
            fontSize: 15,
            height: 1.6,
            color: context.theme.canvasColor,
          ),
          textDirection: TextDirection.rtl,
          markdownEnabled: true,
          onComplete: () {
            ctrl.state.introStreamed.value = true;
          },
        ),
      ),
    );
  }

  /// أين بُحث، فوق النتائج.
  Widget _buildSearchedText(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Text(
        'midadReportSearched'.trParams({'sections': ctrl.state.searchedNames}),
        style: AppTextStyles.titleMedium(
          fontSize: 15,
          height: 1.6,
          color: context.theme.canvasColor,
        ),
      ),
    );
  }
}

/// اقتراح يُبحث عنه بضغطة.
class _SuggestedSearch extends StatelessWidget {
  const _SuggestedSearch(
    this.text, {
    required this.ctrl,
    this.withArrow = false,
  });

  final String text;
  final AiSearchController ctrl;
  final bool withArrow;

  @override
  Widget build(BuildContext context) {
    return ContainerButton(
      title: text,
      horizontalPadding: 8.0,
      withArrow: withArrow,
      backgroundColor: context.theme.colorScheme.surface,
      titleStyle: AppTextStyles.titleSmall(color: Colors.black),
      onPressed: () {
        ctrl.state.searchTextEditing.text = text;
        ctrl.search(text);
      },
    );
  }
}
