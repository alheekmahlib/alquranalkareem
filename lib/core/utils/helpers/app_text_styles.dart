import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '/presentation/controllers/theme_controller.dart';

/// خط احتياطي فيه رموز الترضي والتعظيم وحدها: U+FD40–U+FD4F وU+FDCF وU+FDFE
/// وU+FDFF.
///
/// لا توجد في خطوط التطبيق ولا في خطوط iOS، فيرسمها النظام مربعات استفهام بخط
/// LastResort، وقد تنقلب معها الشرطة والأقواس في الفقرة نفسها.
///
/// يُذكر مع كل `fontFamily`: محرك الرسم لا يورّثه إلى TextSpan يسمّي خطه.
const List<String> honorificsFallback = ['honorifics'];

final RegExp _honorifics = RegExp('[\uFD40-\uFD4F\uFDCF\uFDFE\uFDFF]+');

/// لمقاطع تبنيها الحزمة بخط لا نملك تعديل نمطه، مثل ما بين أقواس التفسير.
extension HonorificsFontSpans on List<InlineSpan> {
  /// يفصل رموز الترضي والتعظيم في مقاطع بخطها، ولا يغيّر النص ولا بقية النمط.
  List<InlineSpan> withHonorificsFont() => [
    for (final span in this)
      if (span is TextSpan && _honorifics.hasMatch(span.text ?? ''))
        TextSpan(style: span.style, children: _split(span.text!))
      else
        span,
  ];

  static List<InlineSpan> _split(String text) {
    final parts = <InlineSpan>[];
    text.splitMapJoin(
      _honorifics,
      onMatch: (m) {
        parts.add(
          TextSpan(
            text: m[0],
            style: TextStyle(fontFamily: honorificsFallback.single),
          ),
        );
        return '';
      },
      onNonMatch: (rest) {
        if (rest.isNotEmpty) parts.add(TextSpan(text: rest));
        return '';
      },
    );
    return parts;
  }
}

class AppTextStyles {
  AppTextStyles._(); // منع إنشاء instance

  static String get _defaultFontFamily =>
      ThemeController.instance.currentFontFamily;

  /// في النمط المبسّط يُقرَّب المقاس إلى 14 أو 16 أو 18 (انظر [UiStyle.fontSize]).
  static double _size(double size) =>
      ThemeController.instance.uiStyle.fontSize(size);
  // ══════════════════════════════════════════════
  //                 HEADINGS
  // ══════════════════════════════════════════════

  /// العنوان الرئيسي الكبير - مثل عناوين الصفحات
  static TextStyle heading1({
    Color? color,
    FontWeight? fontWeight,
    double? fontSize,
    double? letterSpacing,
    double? height,
    TextDecoration? decoration,
    String? fontFamily,
  }) {
    return TextStyle(
      fontSize: _size(fontSize ?? 20),
      fontWeight: fontWeight ?? FontWeight.bold,
      color: color ?? Get.theme.colorScheme.inversePrimary,
      letterSpacing: letterSpacing,
      height: height ?? 1.2,
      decoration: decoration,
      fontFamily: fontFamily ?? _defaultFontFamily,
      fontFamilyFallback: honorificsFallback,
    );
  }

  /// العنوان الثانوي
  static TextStyle heading2({
    Color? color,
    FontWeight? fontWeight,
    double? fontSize,
    double? letterSpacing,
    double? height,
    TextDecoration? decoration,
    String? fontFamily,
  }) {
    return TextStyle(
      fontSize: _size(fontSize ?? 18),
      fontWeight: fontWeight ?? FontWeight.w600,
      color: color ?? Get.theme.colorScheme.inversePrimary,
      letterSpacing: letterSpacing,
      height: height ?? 1.2,
      decoration: decoration,
      fontFamily: fontFamily ?? _defaultFontFamily,
      fontFamilyFallback: honorificsFallback,
    );
  }

  /// العنوان الثالث
  static TextStyle heading3({
    Color? color,
    FontWeight? fontWeight,
    double? fontSize,
    double? letterSpacing,
    double? height,
    TextDecoration? decoration,
    String? fontFamily,
  }) {
    return TextStyle(
      fontSize: _size(fontSize ?? 16),
      fontWeight: fontWeight ?? FontWeight.w400,
      color: color ?? Get.theme.colorScheme.inversePrimary,
      letterSpacing: letterSpacing,
      height: height ?? 1.2,
      decoration: decoration,
      fontFamily: fontFamily ?? _defaultFontFamily,
      fontFamilyFallback: honorificsFallback,
    );
  }

  // ══════════════════════════════════════════════
  //                  TITLES
  // ══════════════════════════════════════════════

  /// عنوان كبير - AppBar أو أقسام رئيسية
  static TextStyle titleLarge({
    Color? color,
    FontWeight? fontWeight,
    double? fontSize,
    double? letterSpacing,
    double? height,
    TextDecoration? decoration,
    String? fontFamily,
  }) {
    return TextStyle(
      fontSize: _size(fontSize ?? 25),
      fontWeight: fontWeight ?? FontWeight.w700,
      color: color ?? Get.theme.colorScheme.inversePrimary,
      letterSpacing: letterSpacing,
      height: height ?? 1.5,
      decoration: decoration,
      fontFamily: fontFamily ?? _defaultFontFamily,
      fontFamilyFallback: honorificsFallback,
    );
  }

  /// عنوان متوسط - عناوين الكاردات
  static TextStyle titleMedium({
    Color? color,
    FontWeight? fontWeight,
    double? fontSize,
    double? letterSpacing,
    double? height,
    TextDecoration? decoration,
    String? fontFamily,
  }) {
    return TextStyle(
      fontSize: _size(fontSize ?? 20),
      fontWeight: fontWeight ?? FontWeight.w400,
      color: color ?? Get.theme.colorScheme.inversePrimary,
      letterSpacing: letterSpacing,
      height: height ?? 1.5,
      decoration: decoration,
      fontFamily: fontFamily ?? _defaultFontFamily,
      fontFamilyFallback: honorificsFallback,
    );
  }

  /// عنوان صغير
  static TextStyle titleSmall({
    Color? color,
    FontWeight? fontWeight,
    double? fontSize,
    double? letterSpacing,
    double? height,
    TextDecoration? decoration,
    String? fontFamily,
  }) {
    return TextStyle(
      fontSize: _size(fontSize ?? 14),
      fontWeight: fontWeight ?? FontWeight.w400,
      color: color ?? Get.theme.colorScheme.inversePrimary,
      letterSpacing: letterSpacing,
      height: height ?? 1.5,
      decoration: decoration,
      fontFamily: fontFamily ?? _defaultFontFamily,
      fontFamilyFallback: honorificsFallback,
    );
  }

  // ══════════════════════════════════════════════
  //                BODY TEXT
  // ══════════════════════════════════════════════

  /// نص الجسم الكبير
  static TextStyle bodyLarge({
    Color? color,
    FontWeight? fontWeight,
    double? fontSize,
    double? letterSpacing,
    double? height,
    TextDecoration? decoration,
    String? fontFamily,
  }) {
    return TextStyle(
      fontSize: _size(fontSize ?? 22),
      fontWeight: fontWeight ?? FontWeight.normal,
      color: color ?? Get.theme.colorScheme.inversePrimary,
      letterSpacing: letterSpacing,
      height: height ?? 1.2,
      decoration: decoration,
      fontFamily: fontFamily ?? _defaultFontFamily,
      fontFamilyFallback: honorificsFallback,
    );
  }

  /// نص الجسم المتوسط - الأكثر استخداماً
  static TextStyle bodyMedium({
    Color? color,
    FontWeight? fontWeight,
    double? fontSize,
    double? letterSpacing,
    double? height,
    TextDecoration? decoration,
    String? fontFamily,
  }) {
    return TextStyle(
      fontSize: _size(fontSize ?? 20),
      fontWeight: fontWeight ?? FontWeight.normal,
      color: color ?? Get.theme.colorScheme.inversePrimary,
      letterSpacing: letterSpacing,
      height: height ?? 1.2,
      decoration: decoration,
      fontFamily: fontFamily ?? _defaultFontFamily,
      fontFamilyFallback: honorificsFallback,
    );
  }

  /// نص الجسم الصغير
  static TextStyle bodySmall({
    Color? color,
    FontWeight? fontWeight,
    double? fontSize,
    double? letterSpacing,
    double? height,
    TextDecoration? decoration,
    String? fontFamily,
  }) {
    return TextStyle(
      fontSize: _size(fontSize ?? 18),
      fontWeight: fontWeight ?? FontWeight.normal,
      color: color ?? Get.theme.colorScheme.inversePrimary,
      letterSpacing: letterSpacing,
      height: height ?? 1.2,
      decoration: decoration,
      fontFamily: fontFamily ?? _defaultFontFamily,
      fontFamilyFallback: honorificsFallback,
    );
  }

  /// نص الجسم الصغير
  static TextStyle bodyNaskh({
    Color? color,
    FontWeight? fontWeight,
    double? fontSize,
    double? letterSpacing,
    double? height,
    TextDecoration? decoration,
    String? fontFamily,
  }) {
    return TextStyle(
      fontSize: _size(fontSize ?? 20),
      fontWeight: fontWeight ?? FontWeight.normal,
      color: color ?? Get.theme.colorScheme.inversePrimary,
      letterSpacing: letterSpacing,
      height: height ?? 1.2,
      decoration: decoration,
      fontFamily: fontFamily ?? 'naskh',
      fontFamilyFallback: honorificsFallback,
    );
  }
}
