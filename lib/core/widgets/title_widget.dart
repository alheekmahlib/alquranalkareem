import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:get/get.dart';

import '../utils/helpers/app_text_styles.dart';
import '../utils/helpers/ui_style.dart';

class TitleWidget extends StatelessWidget {
  final String title;
  final Color? titleColor;
  final Color? containerColor;
  final TextStyle? textStyle;
  final double? horizontalPadding;
  final TextOverflow? titleOverflow;
  const TitleWidget({
    super.key,
    required this.title,
    this.titleColor,
    this.containerColor,
    this.textStyle,
    this.horizontalPadding,
    this.titleOverflow,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding ?? 16.0),
      child: IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (context.ui.showSideLines) ...[
              Container(
                width: 8,
                margin: const EdgeInsets.symmetric(vertical: 4.0),
                decoration: BoxDecoration(
                  color: containerColor ?? Theme.of(context).primaryColorLight,
                  borderRadius: const BorderRadius.all(Radius.circular(8)),
                ),
              ),
              const Gap(8.0),
            ],
            Flexible(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6.0),
                child: Text(
                  title.tr,
                  style:
                      textStyle ??
                      AppTextStyles.titleMedium(
                        color: titleColor ?? Get.theme.hintColor,
                      ),
                  overflow: titleOverflow ?? null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
