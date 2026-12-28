import 'package:family_bottom_sheet/family_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:get/get.dart';

import '/core/utils/constants/extensions/extensions.dart';
import '/core/utils/helpers/ui_style.dart';

extension BottomSheetExtension on void {
  /// يعرض bottomSheet بنمط التطبيق ويعيد future يكتمل عند إغلاقها،
  /// لتمكين المتصل من معرفة لحظة الإغلاق (مثل إعادة ضبط حارس فتح النتائج).
  Future<T?> customBottomSheet<T>(
    Widget child, {
    Color? backgroundColor,
    double? rightPadding,
    double? leftPadding,
    Widget? handleChild,
    Color? handleBackgroundColor,
    Color? handleDotsColor,
    double? bottomSheetWidth,
  }) async {
    // return showModalBottomSheet<T>(
    //   context: Get.context!,
    //   shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    //   backgroundColor: Colors.transparent,
    //   isScrollControlled: true,
    //   useSafeArea: true,
    //   enableDrag: true,
    //   isDismissible: true,
    //   // showDragHandle: true,
    //   constraints: BoxConstraints(
    //     maxWidth:
    //         bottomSheetWidth ??
    //         Get.context!.customOrientation(Get.width, Get.width * .5),
    //   ),
    //   builder: (context) {
    await FamilyModalSheet.show<void>(
      context: Get.context!,
      // السحب من داخل القوائم يمرّرها ولا يحرّك الورقة.
      presentation: const FamilyPresentationStyle.sheet(dragFromScroll: false),
      surfaceBuilder: (context, pages) => _SheetSurface(
        padding: EdgeInsets.only(
          right: rightPadding ?? 8.0,
          left: leftPadding ?? 8.0,
        ),
        child: pages,
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            right: rightPadding ?? 0.0,
            left: leftPadding ?? 0.0,
          ),
          child: _SheetFrame(
            backgroundColor: backgroundColor,
            handleChild: handleChild,
            handleBackgroundColor: handleBackgroundColor,
            handleDotsColor: handleDotsColor,
            child: child,
          ),
        ),
      ),
    );
    return null;
  }

  void customPushToPage(
    BuildContext context,
    Widget child, {
    Color? backgroundColor,
    double? rightPadding,
    double? leftPadding,
    Widget? handleChild,
    Color? handleBackgroundColor,
    Color? handleDotsColor,
    double? bottomSheetWidth,
  }) async {
    // return showModalBottomSheet<T>(
    //   context: Get.context!,
    //   shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    //   backgroundColor: Colors.transparent,
    //   isScrollControlled: true,
    //   useSafeArea: true,
    //   enableDrag: true,
    //   isDismissible: true,
    //   // showDragHandle: true,
    //   constraints: BoxConstraints(
    //     maxWidth:
    //         bottomSheetWidth ??
    //         Get.context!.customOrientation(Get.width, Get.width * .5),
    //   ),
    //   builder: (context) {
    FamilyModalSheet.of(context).pushPage(
      SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            right: rightPadding ?? 0.0,
            left: leftPadding ?? 0.0,
          ),
          child: _SheetFrame(
            backgroundColor: backgroundColor,
            handleChild: handleChild,
            handleBackgroundColor: handleBackgroundColor,
            handleDotsColor: handleDotsColor,
            child: child,
          ),
        ),
      ),
    );
    return null;
  }
}

/// سطح الورقة الشفاف: الإطار المرئي يرسمه [_SheetFrame] لكل صفحة.
///
/// الحزمة ترفع الورقة فوق الكيبورد وتصفّر viewInsets لمحتواها؛ نعيد القيمة
/// هنا لأن بعض الشاشات (مثل KhatmasScreen) تحسب ارتفاعها منها.
class _SheetSurface extends StatelessWidget {
  const _SheetSurface({required this.padding, required this.child});

  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sheetData = MediaQuery.of(context);
    return MediaQuery.fromView(
      view: View.of(context),
      child: Builder(
        builder: (context) => MediaQuery(
          data: sheetData.copyWith(
            viewInsets: MediaQuery.viewInsetsOf(context),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// إطار الورقة المشترك بين [customBottomSheet] و[customPushToPage].
///
/// الكلاسيكي: خط عريض فوق الورقة وكبسولة بنقطتين وحواف 8.
/// المبسّط: بلا الخط، بحواف أوسع ومقبض صغير؛ والنقر على المقبض يغلق
/// الورقة في الشكلين.
class _SheetFrame extends StatelessWidget {
  const _SheetFrame({
    required this.child,
    this.backgroundColor,
    this.handleChild,
    this.handleBackgroundColor,
    this.handleDotsColor,
  });

  final Widget child;
  final Color? backgroundColor;
  final Widget? handleChild;
  final Color? handleBackgroundColor;
  final Color? handleDotsColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSimplified = context.ui.isSimplified;
    final radius = Radius.circular(isSimplified ? 20 : 8);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (handleChild != null) handleChild!,
        if (!isSimplified) ...[
          Container(
            height: 8,
            width: 350,
            margin: const EdgeInsets.symmetric(horizontal: 62.0),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: theme.colorScheme.primary,
            ),
          ),
          const Gap(8.0),
        ],
        Container(
          width: Get.width,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.only(topLeft: radius, topRight: radius),
            color: backgroundColor ?? theme.colorScheme.primaryContainer,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isSimplified)
                Semantics(
                  button: true,
                  label: 'Close',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: Get.back,
                    // مساحة لمس أوسع من المقبض المرسوم.
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24.0,
                        vertical: 10.0,
                      ),
                      child: Container(
                        height: 5,
                        width: 40,
                        decoration: BoxDecoration(
                          color: (handleDotsColor ?? theme.colorScheme.primary)
                              .withValues(alpha: .3),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                )
              else ...[
                const Gap(8.0),
                context.customArrowDown(
                  backgroundColor: handleBackgroundColor,
                  dotsColor: handleDotsColor,
                ),
                const Gap(8.0),
              ],
              child,
            ],
          ),
        ),
      ],
    );
  }
}
