import 'package:flutter/material.dart';
import 'package:gap/gap.dart';

import '/core/utils/helpers/app_text_styles.dart';
import '/core/utils/helpers/ui_style.dart';

/// خيار واحد من مجموعة يُختار منها واحد: عنوان وسطر شرح، مع ودجت في أوله
/// وآخره وشريط تقدّم لما يحتاج تنزيلًا.
///
/// ```dart
/// OptionTile(
///   title: 'streamOnlyMode'.tr,
///   isSelected: mode == AyahPlaybackMode.streamOnly,
///   onTap: () => AudioCtrl.instance.setAyahPlaybackMode(.streamOnly),
/// )
/// ```
class OptionTile extends StatelessWidget {
  const OptionTile({
    super.key,
    required this.title,
    required this.isSelected,
    required this.onTap,
    this.subtitle,
    this.leading,
    this.trailing,
    this.progress,
  });

  final String title;
  final String? subtitle;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget? leading;

  /// مكان علامة الاختيار في آخر الخيار.
  final Widget? trailing;

  /// تقدّم التنزيل (0–1)، أو null إن لم يكن جاريًا.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final radius = BorderRadius.circular(context.ui.radius);
    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: theme.primaryColorLight.withValues(alpha: isSelected ? .3 : .1),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: isSelected
                ? colors.surface.withValues(alpha: .7)
                : Colors.transparent,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      if (leading != null) ...[leading!, const Gap(10)],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              style: AppTextStyles.titleMedium(
                                color: colors.inversePrimary,
                              ),
                            ),
                            if (subtitle != null)
                              Text(
                                subtitle!,
                                style: AppTextStyles.bodySmall().copyWith(
                                  color: colors.inversePrimary.withValues(
                                    alpha: .7,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Gap(8),
                      trailing ??
                          Icon(
                            isSelected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            color: colors.surface,
                          ),
                    ],
                  ),
                ),
              ),
              if (progress != null)
                LinearProgressIndicator(
                  minHeight: 6,
                  value: progress!.clamp(0.0, 1.0),
                  backgroundColor: colors.primary.withValues(alpha: .2),
                  color: colors.surface,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
