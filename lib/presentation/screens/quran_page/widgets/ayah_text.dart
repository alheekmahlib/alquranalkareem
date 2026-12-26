part of '../quran.dart';

/// كلمات [ayah] كما رُسمت في مصحف الرواية المعروضة، أو قائمة فارغة إن لم
/// تكتمل كلماتها بعد. [blocksOf] تعيد كتل الصفحة (1-based).
List<QpcV4WordSegment> riwayahSegmentsOf(
  AyahModel ayah,
  List<QpcV4RenderBlock> Function(int page) blocksOf,
) {
  final segments = <QpcV4WordSegment>[];
  // في غير حفص آيات تكتمل في الصفحة التالية، وصفحتاها من خط واحد.
  for (final page in [ayah.page, if (ayah.page < 604) ayah.page + 1]) {
    for (final block in blocksOf(page).whereType<QpcV4AyahLineBlock>()) {
      for (final segment in block.segments) {
        if (segment.ayahUq != ayah.ayahUQNumber) continue;
        segments.add(segment);
        if (segment.isAyahEnd) return segments;
      }
    }
  }
  return const [];
}

/// نص آية أو آيات بخط الرواية المعروضة.
///
/// في رسم غير حفص رموز لا يرسمها خط حفص (تظهر مربعات)، فتُعرض كلماته من
/// خطوط مصحفه المنزّلة. وفي حفص يُعرض [hafsText]، أو نص الآيات إن لم يُمرّر.
///
/// ```dart
/// AyahText(ayahs: [ayah], style: TextStyle(fontSize: 18), maxLines: 1)
/// ```
class AyahText extends StatefulWidget {
  const AyahText({
    super.key,
    required this.ayahs,
    required this.style,
    this.hafsText,
    this.showAyahNumbers = false,
    this.textAlign = TextAlign.start,
    this.maxLines,
    this.overflow = TextOverflow.clip,
  });

  final List<AyahModel> ayahs;
  final TextStyle style;
  final String? hafsText;

  /// أرقام الآيات في غير حفص؛ في حفص يحملها [hafsText].
  final bool showAyahNumbers;
  final TextAlign textAlign;
  final int? maxLines;
  final TextOverflow overflow;

  @override
  State<AyahText> createState() => _AyahTextState();
}

class _AyahTextState extends State<AyahText> {
  final _quran = QuranCtrl.instance;
  late QuranRecitation _recitation;
  List<InlineSpan> _spans = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(AyahText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_recitation != _quran.currentRecitation ||
        oldWidget.showAyahNumbers != widget.showAyahNumbers ||
        !listEquals(_uqs(oldWidget.ayahs), _uqs(widget.ayahs))) {
      _load();
    }
  }

  static List<int> _uqs(List<AyahModel> ayahs) => [
    for (final ayah in ayahs) ayah.ayahUQNumber,
  ];

  Future<void> _load() async {
    final recitation = _recitation = _quran.currentRecitation;
    // لا تبقَ آية سابقة معروضة ريثما تُحمّل الجديدة.
    _spans = const [];
    if (recitation.isHafs) return;
    final ayahs = widget.ayahs;
    for (final page in {for (final ayah in ayahs) ayah.page}) {
      await QuranFontsService.ensurePagesLoaded(page, radius: 0);
      await _quran.prewarmQpcV4Pages(page - 1);
    }
    // تبدّلت الرواية أو الآيات أثناء التحميل.
    if (!mounted ||
        recitation != _quran.currentRecitation ||
        !listEquals(_uqs(ayahs), _uqs(widget.ayahs))) {
      return;
    }
    setState(() => _spans = [for (final ayah in ayahs) ..._spansOf(ayah)]);
  }

  List<InlineSpan> _spansOf(AyahModel ayah) => [
    TextSpan(
      text: riwayahSegmentsOf(
        ayah,
        _quran.getQpcLayoutBlocksForPageSync,
      ).map((segment) => segment.glyphs).join(),
      style: TextStyle(fontFamily: _quran.getFontPath(ayah.page - 1)),
    ),
    if (widget.showAyahNumbers)
      TextSpan(
        text: '${ayah.ayahNumber}'.convertEnglishNumbersToArabic(
          '${ayah.ayahNumber}\u202F\u202F',
        ),
        style: const TextStyle(
          fontFamily: 'ayahNumber',
          package: 'quran_library',
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    if (_quran.isHafs) {
      return Text(
        widget.hafsText ?? widget.ayahs.map((ayah) => ayah.text).join(' '),
        style: widget.style.copyWith(fontFamily: 'uthmanic2'),
        textAlign: widget.textAlign,
        textDirection: TextDirection.rtl,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
      );
    }
    return Text.rich(
      TextSpan(children: _spans),
      style: widget.style,
      textAlign: widget.textAlign,
      textDirection: TextDirection.rtl,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
    );
  }
}
