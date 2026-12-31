part of '../ai_search.dart';

/// لم يبلغ نص في الأقسام التي بُحث فيها حد الصلة بالسؤال.
///
/// ```dart
/// NothingFound(state: AiSearchController.instance.state)
/// ```
class NothingFound extends StatelessWidget {
  const NothingFound({super.key, required this.state});

  final AiSearchState state;

  @override
  Widget build(BuildContext context) {
    final color = context.theme.colorScheme.surface;
    Text line(String text, {double size = 13, double alpha = 0.7}) => Text(
      text,
      textAlign: TextAlign.center,
      style: AppTextStyles.titleMedium(
        fontSize: size,
        color: color.withValues(alpha: alpha),
      ),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          const IconWidget(),
          Icon(Icons.search_off, size: 48, color: color.withValues(alpha: 0.5)),
          const Gap(6),
          line('noResultsFound'.tr, size: 16, alpha: 0.9),
          if (state.searchedSections.isNotEmpty) ...[
            const Gap(8),
            line(
              'midadReportSearched'.trParams({'sections': state.searchedNames}),
            ),
          ],
          const Gap(8),
          line('tryDifferentQuery'.tr),
        ],
      ),
    );
  }
}
