import 'package:alquranalkareem/core/utils/helpers/ui_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UiStyle.fontSize', () {
    test('classic keeps every size unchanged', () {
      for (final size in [11.0, 14.0, 16.0, 20.0, 25.0, 40.0]) {
        expect(UiStyle.classic.fontSize(size), size);
      }
    });

    test('simplified snaps body sizes to 14 / 16 / 18', () {
      const s = UiStyle.simplified;
      expect(s.fontSize(14), 14);
      expect(s.fontSize(15), 14);
      expect(s.fontSize(16), 16);
      expect(s.fontSize(17), 16);
      expect(s.fontSize(18), 18);
      expect(s.fontSize(20), 18);
      expect(s.fontSize(22), 18);
    });

    test('simplified leaves captions and display sizes alone', () {
      const s = UiStyle.simplified;
      expect(s.fontSize(11), 11);
      expect(s.fontSize(12.5), 12.5);
      expect(s.fontSize(25), 25);
      expect(s.fontSize(40), 40);
    });
  });

  group('UiStyle values', () {
    test('fromMode returns the matching preset', () {
      expect(UiStyle.fromMode(UiStyleMode.classic), UiStyle.classic);
      expect(UiStyle.fromMode(UiStyleMode.simplified), UiStyle.simplified);
      expect(UiStyle.simplified.isSimplified, isTrue);
      expect(UiStyle.classic.showSideLines, isTrue);
      expect(UiStyle.simplified.showSideLines, isFalse);
    });

    test('card is a gradient in classic and a flat colour in simplified', () {
      final theme = ThemeData(primaryColorLight: Colors.green);
      expect(UiStyle.classic.card(theme).gradient, isA<LinearGradient>());
      final flat = UiStyle.simplified.card(theme);
      expect(flat.gradient, isNull);
      expect(flat.color, Colors.green.withValues(alpha: .1));
    });

    test('lerp switches at the midpoint and ignores foreign extensions', () {
      expect(UiStyle.classic.lerp(UiStyle.simplified, .4), UiStyle.classic);
      expect(UiStyle.classic.lerp(UiStyle.simplified, .6), UiStyle.simplified);
      expect(UiStyle.classic.lerp(null, .9), UiStyle.classic);
    });
  });

  testWidgets('context.ui falls back to classic without the extension', (
    tester,
  ) async {
    late UiStyle classicRead, simplifiedRead;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            classicRead = context.ui;
            return Theme(
              data: ThemeData(extensions: const [UiStyle.simplified]),
              child: Builder(
                builder: (inner) {
                  simplifiedRead = inner.ui;
                  return const SizedBox();
                },
              ),
            );
          },
        ),
      ),
    );
    expect(classicRead, UiStyle.classic);
    expect(simplifiedRead.isSimplified, isTrue);
  });
}
