part of '../ai_search.dart';

/// يعرض عند الطلب ما قبل النص وما بعده في كتابه، ولا زر إن لم يكن له جوار.
///
/// ```dart
/// PassageContext(before: 'ما قبله', after: 'ما بعده', style: style,
///   color: color, full: Text(text), child: Text(text, maxLines: 5))
/// ```
class PassageContext extends StatefulWidget {
  const PassageContext({
    super.key,
    required this.before,
    required this.after,
    required this.style,
    required this.color,
    required this.full,
    required this.child,
  });

  final String? before;
  final String? after;
  final TextStyle style;
  final Color color;

  /// النص كاملًا، ليتصل بما قبله وما بعده.
  final Widget full;

  /// النص حين يكون وحده.
  final Widget child;

  @override
  State<PassageContext> createState() => _PassageContextState();
}

class _PassageContextState extends State<PassageContext> {
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final PassageContext(:before, :after, :style, :color) = widget;
    if (before == null && after == null) return widget.child;
    final faded = style.copyWith(color: style.color?.withValues(alpha: 0.65));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_isOpen && before != null) ...[
          Text(before, style: faded),
          const Gap(8),
        ],
        if (_isOpen) widget.full else widget.child,
        if (_isOpen && after != null) ...[
          const Gap(8),
          Text(after, style: faded),
        ],
        TextButton.icon(
          onPressed: () => setState(() => _isOpen = !_isOpen),
          style: TextButton.styleFrom(
            foregroundColor: color,
            padding: EdgeInsets.zero,
          ),
          icon: Icon(
            _isOpen ? Icons.unfold_less_rounded : Icons.unfold_more_rounded,
            size: 16,
          ),
          label: Text(
            _isOpen ? 'midadHideContext'.tr : 'midadShowContext'.tr,
            style: AppTextStyles.titleMedium(color: color, fontSize: 12),
          ),
        ),
      ],
    );
  }
}
