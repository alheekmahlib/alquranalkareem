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
          const Gap(12),
          Text('uiStyleTitle'.tr, style: AppTextStyles.titleSmall()),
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

/// الاختيار بين الشكل الكلاسيكي والمبسّط؛ الألوان تبقى من الثيم المختار.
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
          final isSelected = themeCtrl.uiStyleMode == mode;
          return Expanded(
            child: ContainerButton(
              onPressed: () => themeCtrl.setUiStyle(mode),
              horizontalMargin: 4.0,
              verticalMargin: 4.0,
              horizontalPadding: 8.0,
              verticalPadding: 10.0,
              isTitleCentered: true,
              title: _titles[mode]!,
              titleColor: isSelected
                  ? Theme.of(context).colorScheme.inverseSurface
                  : Theme.of(
                      context,
                    ).colorScheme.inversePrimary.withValues(alpha: .6),
              value: isSelected.obs,
              isSelectable: true,
            ),
          );
        }).toList(),
      ),
    );
  }
}
