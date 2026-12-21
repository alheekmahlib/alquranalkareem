import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:get/get.dart';

import '/core/widgets/container_button.dart';
import '../../presentation/controllers/theme_controller.dart';
import '../utils/constants/svg_constants.dart';
import '../utils/helpers/app_text_styles.dart';
import '../utils/helpers/ui_style.dart';

class ThemeChange extends StatelessWidget {
  const ThemeChange({super.key});

  @override
  Widget build(BuildContext context) {
    final themeCtrl = ThemeController.instance;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        children: [
          Text('themeTitle'.tr, style: AppTextStyles.titleMedium()),
          const Gap(4),
          Divider(
            thickness: 1.0,
            height: 1.0,
            endIndent: 32.0,
            indent: 32.0,
            color: Theme.of(context).primaryColorLight.withValues(alpha: .5),
          ),
          const Gap(2),
          SizedBox(
            width: Get.width,
            child: Wrap(
              alignment: WrapAlignment.center,
              children: List.generate(
                AppTheme.values.length,
                (index) => ContainerButton(
                  onPressed: () {
                    themeCtrl.setTheme(AppTheme.values[index]);
                    Get.forceAppUpdate();
                  },
                  horizontalMargin: 4.0,
                  verticalMargin: 4.0,
                  horizontalPadding: 10.0,
                  verticalPadding: 8.0,
                  svgWidth: 50,
                  svgHeight: 50,
                  // height: 75,
                  value: (AppTheme.values[index] == themeCtrl.currentTheme).obs,
                  isSelectable: true,
                  svgPath: SvgPath.svgHomeQuranLogo,
                  backgroundColor: getBackgroundColorByTheme(
                    AppTheme.values[index],
                  ),
                ),
              ),
            ),
          ),
          const Gap(24),
          Text('uiStyleTitle'.tr, style: AppTextStyles.titleMedium()),
          const Gap(4),
          Divider(
            thickness: 1.0,
            height: 1.0,
            endIndent: 32.0,
            indent: 32.0,
            color: Theme.of(context).primaryColorLight.withValues(alpha: .5),
          ),
          const Gap(8),
          const Gap(4),
          const _UiStyleSwitch(),
        ],
      ),
    );
  }

  Color getBackgroundColorByTheme(AppTheme theme) {
    switch (theme) {
      case AppTheme.blue:
        return const Color(0xff404C6E);
      case AppTheme.dark:
        return const Color(0xff1E1E1E);
      case AppTheme.brown:
        return const Color(0xff583623);
      case AppTheme.green:
        return const Color(0xff606C38);
    }
  }
}

/// الاختيار بين الشكل الكلاسيكي والمبسّط: بطاقتان في كل منهما معاينة
/// مصغّرة للشكل بألوان الثيم الحالي.
class _UiStyleSwitch extends StatelessWidget {
  const _UiStyleSwitch();

  static const _titles = {
    UiStyleMode.classic: 'uiStyleClassic',
    UiStyleMode.simplified: 'uiStyleSimplified',
  };

  @override
  Widget build(BuildContext context) {
    return GetBuilder<ThemeController>(
      id: 'ui_style',
      builder: (themeCtrl) => Row(
        children: UiStyleMode.values.map((mode) {
          return Expanded(
            child: _UiStyleCard(
              title: _titles[mode]!,
              mode: mode,
              isSelected: themeCtrl.uiStyleMode == mode,
              onTap: () => themeCtrl.setUiStyle(mode),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _UiStyleCard extends StatelessWidget {
  const _UiStyleCard({
    required this.title,
    required this.mode,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final UiStyleMode mode;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.inverseSurface;
    return Padding(
      padding: const EdgeInsets.all(4.0),
      child: Material(
        color: theme.primaryColorLight.withValues(alpha: isSelected ? .2 : .08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isSelected ? accent : Colors.transparent,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10.0),
            child: Column(
              children: [
                _UiStylePreview(mode: mode),
                const Gap(10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isSelected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 20,
                      color: isSelected
                          ? accent
                          : theme.colorScheme.inversePrimary.withValues(
                              alpha: .4,
                            ),
                    ),
                    const Gap(6),
                    Flexible(
                      child: Text(
                        title.tr,
                        style: AppTextStyles.titleMedium(
                          color: isSelected
                              ? accent
                              : theme.colorScheme.inversePrimary,
                          fontWeight: isSelected ? FontWeight.w600 : null,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// رسم مصغّر لشاشة: شريط علوي وبطاقتان. الكلاسيكي بمربعات الزوايا
/// والخط والشرائط الجانبية، والمبسّط بطاقات مسطّحة بلا زخارف.
class _UiStylePreview extends StatelessWidget {
  const _UiStylePreview({required this.mode});

  final UiStyleMode mode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isClassic = mode == UiStyleMode.classic;
    final primary = theme.colorScheme.primary;
    final light = theme.primaryColorLight;
    final radius = BorderRadius.circular(isClassic ? 3 : 6);

    Widget card(double height) => Row(
      children: [
        if (isClassic) ...[
          Container(
            width: 3,
            height: height,
            decoration: BoxDecoration(
              color: light,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const Gap(4),
        ],
        Expanded(
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: light.withValues(alpha: isClassic ? .3 : .18),
              borderRadius: radius,
            ),
          ),
        ),
      ],
    );

    return Container(
      height: 96,
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: primary.withValues(alpha: .12)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SizedBox(
            height: 24,
            child: Stack(
              children: [
                if (isClassic) ...[
                  Align(
                    alignment: Alignment.topLeft,
                    child: Container(width: 16, height: 24, color: primary),
                  ),
                  Align(
                    alignment: Alignment.topRight,
                    child: Container(width: 16, height: 24, color: primary),
                  ),
                ],
                Container(
                  height: 18,
                  margin: EdgeInsets.symmetric(horizontal: isClassic ? 7 : 0),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: isClassic
                        ? const BorderRadius.vertical(
                            bottom: Radius.circular(3),
                          )
                        : null,
                    border: isClassic
                        ? null
                        : Border(
                            bottom: BorderSide(
                              color: primary.withValues(alpha: .15),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
          if (isClassic)
            Container(
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: primary,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [card(18), card(18)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
