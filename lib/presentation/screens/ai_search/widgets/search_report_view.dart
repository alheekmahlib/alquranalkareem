part of '../ai_search.dart';

/// رسالة البحث أعلى الإجابة: أين بُحث، ومن أي الكتب جاءت النصوص المعروضة.
///
/// ```dart
/// SearchReportView(
///   report: message.report!,
///   quotations: message.quotations,
///   onBookTap: (quotation) => scrollTo(quotation),
/// )
/// ```
class SearchReportView extends StatelessWidget {
  const SearchReportView({
    super.key,
    required this.report,
    required this.quotations,
    required this.onBookTap,
    this.textColor,
  });

  final SearchReport report;
  final List<Quotation> quotations;

  /// يُستدعى بأول نص معروض من الكتاب المضغوط.
  final ValueChanged<Quotation> onBookTap;

  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final color = textColor ?? context.theme.canvasColor;
    final books = SearchReport.books(quotations);
    final count = books.values.fold(0, (sum, count) => sum + count);

    TextStyle style({double size = 14, double alpha = 1, FontWeight? weight}) =>
        AppTextStyles.titleMedium(
          fontSize: size,
          height: 1.6,
          fontWeight: weight,
          color: color.withValues(alpha: alpha),
        );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (report.searched.isNotEmpty)
            Text(
              'midadReportSearched'.trParams({
                'sections': SearchReport.labels(report.searched),
              }),
              style: style(size: 15),
            ),
          if (report.unavailable.isNotEmpty) ...[
            const Gap(4),
            Text(
              'midadReportUnavailable'.trParams({
                'sections': SearchReport.labels(report.unavailable),
              }),
              style: style(alpha: 0.8),
            ),
          ],
          if (report.notice case final notice?) ...[
            const Gap(4),
            Text(notice.labelKey.tr, style: style(alpha: 0.8)),
          ],
          if (books.isEmpty) ...[
            const Gap(4),
            Text('midadReportNothing'.tr, style: style(size: 15)),
          ] else ...[
            const Gap(8),
            Text(
              'midadReportCount'.trParams({'count': '$count'}),
              style: style(weight: FontWeight.w600),
            ),
            for (final MapEntry(key: book, value: count) in books.entries)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onBookTap(
                  quotations.firstWhere((q) => SearchReport.bookOf(q) == book),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Row(
                    children: [
                      Expanded(child: Text(book, style: style(alpha: 0.85))),
                      const Gap(12),
                      Text('$count', style: style(alpha: 0.7)),
                      const Gap(4),
                      Icon(
                        Icons.keyboard_arrow_down,
                        size: 18,
                        color: color.withValues(alpha: 0.7),
                      ),
                    ],
                  ),
                ),
              ),
            if (report.isRuling) ...[
              const Gap(4),
              Text('midadReportNotFatwa'.tr, style: style(size: 13)),
            ],
          ],
        ],
      ),
    );
  }
}
