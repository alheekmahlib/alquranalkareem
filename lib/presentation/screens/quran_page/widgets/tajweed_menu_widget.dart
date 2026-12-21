part of '../quran.dart';

class TajweedMenuWidget extends StatelessWidget {
  TajweedMenuWidget({super.key});

  final quranCtrl = QuranController.instance;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final orientation = MediaQuery.of(context).orientation;
    return (orientation == Orientation.landscape) &&
            !(Responsive.isMobile(context) ||
                Responsive.isMobileLarge(context) ||
                Responsive.isTablet(context) ||
                Responsive.isDesktop(context))
        ? const SizedBox.shrink()
        : FloatingMenuExpendable(
            controller: quranCtrl.state.floatingController,
            panelWidth: 460,
            panelHeight: 460,
            handleWidth: 80,
            handleHeight: 60,
            expandPanelFromHandle: true,
            initialPosition: ui.showSideLines
                ? const Offset(12, 130)
                : const Offset(12, 110),
            openMode: FloatingMenuExpendableOpenMode.vertical,
            style: FloatingMenuExpendableStyle(
              // Background barrier
              showBarrierWhenOpen: true,
              barrierDismissible: true,
              barrierColor: context.theme.colorScheme.primaryContainer
                  .withValues(alpha: 0.3),
              barrierBlurSigmaX: 10,
              barrierBlurSigmaY: 10,
              panelDecoration: BoxDecoration(
                color: context.theme.primaryColorLight,
                borderRadius: BorderRadius.circular(8),
              ),
              panelBorderRadius: BorderRadius.circular(8),
            ),
            // هدف جولة المصحف هو المقبض وحده، حيث يتحرك ويتمدد.
            handleChild: KeyedSubtree(
              key: MushafTourKeys.alwaqf,
              // المبسّط: المقبض على خلفية بلون الثيم كي لا يضيع فوق الصفحة.
              child: context.ui.isSimplified
                  ? Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: context.theme.primaryColorLight,
                        borderRadius: BorderRadius.circular(context.ui.radius),
                      ),
                      child: customSvg(
                        SvgPath.svgAlwaqfMushafOrthographic,
                        height: 34,
                      ),
                    )
                  : customSvg(SvgPath.svgAlwaqfMushafOrthographic, height: 40),
            ),
            panelChild: AlwaqfScreen(),
          );
  }
}
