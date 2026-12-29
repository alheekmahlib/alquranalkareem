part of '../ai_search.dart';

/// مؤشر يظهر أثناء استدعاء أداة ويذكر الأقسام التي يُبحث فيها الآن.
class ToolCallIndicator extends StatelessWidget {
  const ToolCallIndicator({super.key, required this.toolName});

  final String toolName;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final sections = MidadSection.searchedBy(toolName, category: 'mixed');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: theme.colorScheme.surface.withValues(alpha: 0.5),
            ),
          ),
          const Gap(10),
          Flexible(
            child: Text(
              'midadSearchingIn'.trParams({
                'sections': SearchReport.labels(sections),
              }),
              style: AppTextStyles.titleMedium(
                fontSize: 13,
                color: theme.colorScheme.surface.withValues(alpha: 0.6),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
