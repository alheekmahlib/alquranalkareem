import 'package:flutter/material.dart';

/// نمط الواجهة: الكلاسيكي (الشكل الأصلي) أو المبسّط.
enum UiStyleMode { classic, simplified }

/// قيم الزخرفة التي يختلف فيها النمطان.
///
/// تقرؤها الـ Widgets القائمة عبر `context.ui` بدل القيم الثابتة، فيبقى
/// للواجهة كود واحد، ويتغيّر شكلها بتغيّر هذه القيم فقط. القيم لا تحمل
/// ألوانًا: الألوان تبقى من `ColorScheme`، فيعمل النمطان مع كل الثيمات.
@immutable
class UiStyle extends ThemeExtension<UiStyle> {
  const UiStyle({
    required this.mode,
    required this.showSideLines,
    required this.showCornerBlocks,
    required this.showCoverOrnaments,
    required this.showBarShadows,
    required this.radius,
  });

  final UiStyleMode mode;

  /// الشرائط الرأسية (8px) بجانب الأزرار والعناوين.
  final bool showSideLines;

  /// مربعات الزوايا في الأشرطة العلوية والسفلية والخط الأفقي تحتها.
  final bool showCornerBlocks;

  /// الزخارف وشعار القرآن على أغلفة الكتب.
  final bool showCoverOrnaments;

  /// ظلال الأشرطة العائمة.
  final bool showBarShadows;

  /// نصف قطر حواف البطاقات والأزرار.
  final double radius;

  bool get isSimplified => mode == UiStyleMode.simplified;

  static const UiStyle classic = UiStyle(
    mode: UiStyleMode.classic,
    showSideLines: true,
    showCornerBlocks: true,
    showCoverOrnaments: true,
    showBarShadows: true,
    radius: 8,
  );

  static const UiStyle simplified = UiStyle(
    mode: UiStyleMode.simplified,
    showSideLines: false,
    showCornerBlocks: false,
    showCoverOrnaments: false,
    showBarShadows: false,
    radius: 12,
  );

  static UiStyle fromMode(UiStyleMode mode) =>
      mode == UiStyleMode.simplified ? simplified : classic;

  /// خلفية بطاقات الرئيسية: تدرّج في الكلاسيكي، ولون واحد في المبسّط.
  BoxDecoration card(ThemeData theme, {BorderRadiusGeometry? borderRadius}) {
    final base = theme.primaryColorLight;
    final r = borderRadius ?? BorderRadius.circular(12);
    if (isSimplified) {
      return BoxDecoration(color: base.withValues(alpha: .1), borderRadius: r);
    }
    return BoxDecoration(
      gradient: LinearGradient(
        colors: [
          base.withValues(alpha: .01),
          base.withValues(alpha: .05),
          base.withValues(alpha: .1),
          base.withValues(alpha: .15),
        ],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0.0, 0.4, 0.8, 1.0],
      ),
      borderRadius: r,
    );
  }

  /// يقرّب مقاس الخط في المبسّط إلى ثلاثة مقاسات: 14 و16 و18.
  ///
  /// ما دون 13 (الحواشي والشارات) وما فوق 24 (الأرقام والعناوين الكبيرة)
  /// يبقى كما هو كي لا يفيض في الأماكن الضيقة.
  double fontSize(double size) {
    if (!isSimplified || size < 13 || size > 24) return size;
    if (size <= 15) return 14;
    if (size <= 17) return 16;
    return 18;
  }

  @override
  UiStyle copyWith({
    UiStyleMode? mode,
    bool? showSideLines,
    bool? showCornerBlocks,
    bool? showCoverOrnaments,
    bool? showBarShadows,
    double? radius,
  }) {
    return UiStyle(
      mode: mode ?? this.mode,
      showSideLines: showSideLines ?? this.showSideLines,
      showCornerBlocks: showCornerBlocks ?? this.showCornerBlocks,
      showCoverOrnaments: showCoverOrnaments ?? this.showCoverOrnaments,
      showBarShadows: showBarShadows ?? this.showBarShadows,
      radius: radius ?? this.radius,
    );
  }

  /// النمطان لا ينتقلان تدريجيًا: القيم منطقية، فيُبدَّل في منتصف الانتقال.
  @override
  UiStyle lerp(ThemeExtension<UiStyle>? other, double t) {
    if (other is! UiStyle) return this;
    return t < .5 ? this : other;
  }
}

extension UiStyleContext on BuildContext {
  /// قيم النمط الحالي، أو الكلاسيكي إن لم يُضف الامتداد إلى الثيم.
  UiStyle get ui => Theme.of(this).extension<UiStyle>() ?? UiStyle.classic;
}
