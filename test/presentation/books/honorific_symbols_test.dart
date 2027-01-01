import 'dart:io';

import 'package:alquranalkareem/core/utils/helpers/app_text_styles.dart';
import 'package:alquranalkareem/presentation/screens/books/books.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_library/quran_library.dart' as ql;

/// رموز الترضي والتعظيم (U+FD40–U+FD4F وU+FDCF وU+FDFE وU+FDFF) لا يحويها خط
/// `naskh` ولا خطوط iOS، فيرسمها النظام بخط LastResort مربعاتِ استفهام، وتنقلب
/// معها الشرطة والأقواس المجاورة في الفقرة نفسها.
void main() {
  const fontAsset = 'assets/fonts/NotoNaskhArabic-Honorifics.ttf';
  const naskhAsset = 'assets/fonts/NotoNaskhArabic-VariableFont_wght.ttf';

  /// عرض ﵁ في الخط: 1312 من 1000 وحدة.
  const symbolWidth = 1.312;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final (family, asset) in [
      ('naskh', naskhAsset),
      (honorificsFallback.single, fontAsset),
    ]) {
      final bytes = ByteData.sublistView(File(asset).readAsBytesSync());
      await (FontLoader(family)..addFont(Future.value(bytes))).load();
    }
  });

  /// عرض ﵁ كما رسمه المحرك، منسوبًا إلى حجم الخط [fontSize].
  double drawnWidth(InlineSpan span, double fontSize) {
    final painter = TextPainter(text: span, textDirection: TextDirection.rtl)
      ..layout();
    final at = span.toPlainText().indexOf('\uFD41');
    final box = painter
        .getBoxesForSelection(
          TextSelection(baseOffset: at, extentOffset: at + 1),
        )
        .single;
    return (box.right - box.left) / fontSize;
  }

  test('خط الرموز يحويها كلها ولا يحوي غيرها', () {
    final covered = _codePoints(File(fontAsset).readAsBytesSync());

    expect(covered, {
      for (var c = 0xFD40; c <= 0xFD4F; c++) c,
      0xFDCF,
      0xFDFE,
      0xFDFF,
    });
  });

  test('خط الرموز مسجَّل في pubspec بالاسم الذي تطلبه الأنماط', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      matches(
        RegExp(
          'family: ${honorificsFallback.single}\\s+fonts:\\s+'
          '- asset: $fontAsset',
        ),
      ),
    );
  });

  testWidgets('يُرسم الرمز من خطه في أنماط التطبيق', (tester) async {
    for (final style in [
      AppTextStyles.titleMedium(),
      AppTextStyles.titleSmall(),
      AppTextStyles.bodyNaskh(),
    ]) {
      final span = TextSpan(
        children: [TextSpan(text: 'عن أنس \uFD41', style: style)],
      );
      expect(
        drawnWidth(span, style.fontSize!),
        moreOrLessEquals(symbolWidth, epsilon: .02),
      );
    }
    // مؤقّت GetStorage الذي ينشئه ThemeController عند أول قراءة.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('يُرسم الرمز داخل الأقواس في متن الكتاب', (tester) async {
    final span = TextSpan(
      style: const TextStyle(fontSize: 20),
      children: TextSpanExtension('(عن أنس \uFD41)').toFlutterText(false),
    );
    expect(drawnWidth(span, 20), moreOrLessEquals(symbolWidth, epsilon: .02));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('يُرسم الرمز في متن التفسير وداخل أقواسه', (tester) async {
    // الحزمة تجعل ما بين الأقواس بخط hafs، وهو لا يحوي الرموز.
    for (final text in ['عن أنس \uFD41 قال', 'قال (عن أنس \uFD41) ثم']) {
      final span = TextSpan(
        style: const TextStyle(fontSize: 20),
        children: ql.TextSpanExtension(
          text,
        ).toFlutterText(false).withHonorificsFont(),
      );
      expect(span.toPlainText(), contains(text));
      expect(drawnWidth(span, 20), moreOrLessEquals(symbolWidth, epsilon: .02));
    }
    await tester.pump(const Duration(seconds: 1));
  });

  test('withHonorificsFont يترك ما لا رمز فيه كما هو', () {
    const spans = <InlineSpan>[
      TextSpan(
        text: 'نص',
        style: TextStyle(fontFamily: 'hafs'),
      ),
      WidgetSpan(child: SizedBox()),
    ];
    expect(spans.withHonorificsFont(), spans);
  });

  test('كل نمط naskh في هذه الأقسام يذكر الخط الاحتياطي', () {
    final missing = <String>[];
    for (final folder in [
      'lib/core',
      'lib/presentation/screens/adhkar',
      'lib/presentation/screens/books',
      'lib/presentation/screens/home',
      'lib/presentation/screens/quran_page',
    ]) {
      for (final file in Directory(
        folder,
      ).listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        final code = file.readAsStringSync().replaceAll(
          RegExp(r'^\s*//.*$', multiLine: true),
          '',
        );
        // `package` يضيف بادئة الحزمة إلى الخط الاحتياطي فلا يُعثر عليه.
        if (RegExp(
          "fontFamily: ['\"]naskh['\"]"
          r'(?!,\s*fontFamilyFallback: honorificsFallback,?\s*(?!package:)[\w)])',
        ).hasMatch(code)) {
          missing.add(file.path);
        }
      }
    }
    expect(missing, isEmpty);
  });
}

/// المحارف التي يغطيها الخط، من جدول cmap بصيغته الرابعة.
Set<int> _codePoints(Uint8List bytes) {
  final d = ByteData.sublistView(bytes);
  var cmap = -1;
  for (var i = 0; i < d.getUint16(4); i++) {
    final record = 12 + i * 16;
    if (String.fromCharCodes(bytes, record, record + 4) == 'cmap') {
      cmap = d.getUint32(record + 8);
    }
  }
  for (var i = 0; i < d.getUint16(cmap + 2); i++) {
    final table = cmap + d.getUint32(cmap + 4 + i * 8 + 4);
    if (d.getUint16(table) != 4) continue;
    final segX2 = d.getUint16(table + 6);
    return {
      for (var s = 0; s < segX2; s += 2)
        for (
          var c = d.getUint16(table + 16 + segX2 + s);
          c <= d.getUint16(table + 14 + s) && c != 0xFFFF;
          c++
        )
          c,
    };
  }
  throw StateError('لا جدول cmap بالصيغة الرابعة');
}
