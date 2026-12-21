import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:get/get.dart';

import '/presentation/controllers/general/app_section.dart';
import '/presentation/controllers/general/general_controller.dart';
import '../../../../core/tour/home_tour_script.dart';
import '../../../../core/utils/constants/svg_constants.dart';
import '../../../../core/utils/helpers/app_text_styles.dart';
import '/core/utils/helpers/ui_style.dart';
import '../../../../core/widgets/buttom_with_line.dart';
import '../../books/books.dart';

class BooksSection extends StatelessWidget {
  const BooksSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16.0),
      decoration: context.ui.card(context.theme),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 8.0,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32.0,
                        vertical: 4.0,
                      ),
                      decoration: BoxDecoration(
                        color: context.theme.colorScheme.surface.withValues(
                          alpha: .4,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'islamicLibrary'.tr,
                          style: AppTextStyles.titleMedium(),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
                const Gap(16),
                ButtomWithLine(
                  // هدف جولة الصفحة الرئيسية: زر المكتبة الإسلامية.
                  key: HomeTourKeys.islamicLibrary,
                  isRtl: false,
                  title: 'islamicLibrary',
                  svgPath: SvgPath.svgBooksIslamicLibrary,
                  onTap: () =>
                      GeneralController.instance.open(AppSection.books),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: Hero(
              tag: 'lastReadBooks',
              child: BooksLastRead(
                horizontalMargin: 16.0,
                horizontalPadding: 0.0,
                verticalMargin: 16.0,
                backgroundColor: context.theme.colorScheme.primaryContainer
                    .withValues(alpha: .5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
