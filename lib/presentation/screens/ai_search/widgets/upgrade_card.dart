part of '../ai_search.dart';

/// بطاقة الترقية من الإصدار السابق: تظهر ما دام عند المستخدم قسم منه.
///
/// ```dart
/// UpgradeCard(ctrl: AiSearchController.instance, canSkip: true)
/// ```
class UpgradeCard extends StatelessWidget {
  const UpgradeCard({super.key, required this.ctrl, this.canSkip = false});

  final AiSearchController ctrl;

  /// زر «تخطي». لا حاجة إليه في القائمة العائمة، فهي مكان البطاقة بعده.
  final bool canSkip;

  @override
  Widget build(BuildContext context) {
    final color = context.theme.colorScheme.surface;
    return Obx(() {
      final state = ctrl.state;
      final isUpgrading = state.isUpgrading.value;
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.upgrade_rounded, size: 20, color: color),
                const Gap(8),
                Expanded(
                  child: Text(
                    'midadUpgradeTitle'.tr,
                    style: AppTextStyles.titleMedium(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            const Gap(4),
            Text(
              'midadUpgradeDesc'.tr,
              style: AppTextStyles.titleMedium(
                fontSize: 13,
                color: color.withValues(alpha: 0.8),
              ),
            ),
            const Gap(8),
            if (isUpgrading)
              _UpgradeProgress(state: state)
            else
              Text(
                'midadUpgradeSizes'.trParams({
                  'download': formatMegabytes(state.upgradeBytes),
                  'delete': formatMegabytes(state.oldBytes.value),
                }).convertNumbersToCurrentLang(),
                style: AppTextStyles.titleSmall(
                  fontSize: 12,
                  color: color.withValues(alpha: 0.7),
                ),
              ),
            const Gap(12),
            Row(
              children: [
                Expanded(
                  child: _button(
                    context,
                    isUpgrading ? 'cancel'.tr : 'midadUpgradeAction'.tr,
                    isUpgrading ? ctrl.cancelUpgrade : ctrl.upgrade,
                  ),
                ),
                if (canSkip && !isUpgrading) ...[
                  const Gap(8),
                  Expanded(
                    child: _button(
                      context,
                      'skip'.tr,
                      ctrl.skipUpgrade,
                      isSecondary: true,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      );
    });
  }

  Widget _button(
    BuildContext context,
    String title,
    VoidCallback onPressed, {
    bool isSecondary = false,
  }) {
    final color = context.theme.colorScheme.surface;
    return ContainerButton(
      onPressed: onPressed,
      height: 40,
      isTitleCentered: true,
      horizontalPadding: 8,
      verticalPadding: 2,
      backgroundColor: isSecondary ? color.withValues(alpha: 0.15) : color,
      // عنوان الزر نفسه لا يضيق، فيخرج عن حافته مع الخط المكبّر.
      child: Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            title,
            style: AppTextStyles.titleSmall(color: isSecondary ? color : null),
          ),
        ),
      ),
    );
  }
}

/// ما يُنزَّل الآن من الترقية ومقداره.
class _UpgradeProgress extends StatelessWidget {
  const _UpgradeProgress({required this.state});

  final AiSearchState state;

  @override
  Widget build(BuildContext context) {
    final color = context.theme.colorScheme.surface;
    return Obx(() {
      final section = SearchSection.all.firstWhereOrNull(
        (s) => s.id == state.downloadingSectionId.value,
      );
      final (title, bytes, progress, status) = section == null
          ? (
              'sharedFiles'.tr,
              DeviceSearch.modelDownloadBytes,
              state.sharedProgress.value,
              state.sharedStatus.value,
            )
          : (
              section.title,
              section.file?.downloadBytes ?? 0,
              state.sectionProgress(section.id).value,
              state.sectionStatus(section.id).value,
            );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '$title: ${status.isEmpty ? formatProgress(progress, bytes) : status}'
                .convertNumbersToCurrentLang(),
            style: AppTextStyles.titleSmall(
              fontSize: 12,
              color: color.withValues(alpha: 0.8),
            ),
          ),
          const Gap(8),
          LinearProgressIndicator(
            // بعد التنزيل يُفك الضغط ويُفحص الملف، ولا مقدار له.
            value: status.isEmpty ? progress : null,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
            color: color,
            backgroundColor: color.withValues(alpha: 0.2),
          ),
        ],
      );
    });
  }
}

/// سبب توقف آخر تنزيل، ولا يظهر إن لم يتوقف.
class DownloadErrorText extends StatelessWidget {
  const DownloadErrorText({super.key, required this.state});

  final AiSearchState state;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final error = state.downloadError.value;
      if (error.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          error,
          textAlign: TextAlign.center,
          style: AppTextStyles.titleMedium(
            fontSize: 13,
            color: context.theme.colorScheme.error,
          ),
        ),
      );
    });
  }
}
