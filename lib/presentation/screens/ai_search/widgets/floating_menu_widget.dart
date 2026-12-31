part of '../ai_search.dart';

class FloatingMenuWidget extends StatefulWidget {
  const FloatingMenuWidget({super.key, required this.ctrl});

  final AiSearchController ctrl;

  @override
  State<FloatingMenuWidget> createState() => _FloatingMenuWidgetState();
}

class _FloatingMenuWidgetState extends State<FloatingMenuWidget> {
  /// واحد ما بقيت القائمة: الصفحة يُعاد بناؤها عند اكتمال التنزيل، ولو أُنشئ
  /// غيره لعُدّت القائمة المفتوحة مغلقة وزالت خلفيتها.
  final _menu = FloatingMenuExpendableController(initialIsOpen: false);

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    return FloatingMenuExpendable(
      controller: _menu,
      panelWidth: 460,
      panelHeight: 460,
      handleWidth: 40,
      handleHeight: 40,
      expandPanelFromHandle: true,
      initialPosition: ctrl.floatingMenuPosition,
      startDocked: false,
      onPositionChanged: ctrl.savePosition,
      openMode: FloatingMenuExpendableOpenMode.vertical,
      style: FloatingMenuExpendableStyle(
        showBarrierWhenOpen: true,
        barrierDismissible: true,
        barrierColor: context.theme.colorScheme.primaryContainer.withValues(
          alpha: 0.3,
        ),
        barrierBlurSigmaX: 10,
        barrierBlurSigmaY: 10,
        handleMaterialColor: context.theme.canvasColor,
        panelDecoration: BoxDecoration(
          color: context.theme.colorScheme.primary,
          borderRadius: BorderRadius.circular(8),
        ),
        panelBorderRadius: BorderRadius.circular(8),
      ),
      // مقبض القائمة هدف جولة مداد: KeyedSubtree حتى لا يرث المفتاح حجمة
      // من الحزمة بل حجم الودجت الداخلي نفسه.
      handleChild: KeyedSubtree(
        key: MidadTourKeys.floatingMenu,
        child: const SizedBox().customSvg(SvgPath.svgHomeSetting, height: 30),
      ),
      panelChild: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Obx(() {
            if (ctrl.state.outdatedSections.isNotEmpty) {
              return UpgradeCard(ctrl: ctrl);
            }
            if (ctrl.state.isSharedLoaded.value) return const SizedBox.shrink();
            return SharedDownloadCard(onDownload: ctrl.downloadShared);
          }),
          DownloadErrorText(state: ctrl.state),
          Obx(
            () => Column(
              children: [
                for (final section in ctrl.state.listedSections)
                  SectionDownloadCard(
                    section: section,
                    onDownload: () => ctrl.downloadSection(section),
                  ),
              ],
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
        ],
      ),
    );
  }
}
