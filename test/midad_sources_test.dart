import 'dart:io';

import 'package:alquranalkareem/presentation/screens/about_app/midad_sources.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'fixtures/midad/device.dart';
import 'fixtures/midad/support.dart';

void main() {
  setUpAll(initMidadStorage);

  testWidgets('the model and the texts are credited with their licences', (
    tester,
  ) async {
    Get.testMode = true;
    Get.addTranslations({'ar': midadLocale('ar')});
    Get.locale = const Locale('ar');
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: MidadSourcesText())),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('PIRED-Arabic-Retrieval'), findsOneWidget);
    expect(find.textContaining('CC BY-NC 4.0'), findsOneWidget);
    expect(find.textContaining('جوامع الكلم'), findsOneWidget);
    expect(find.textContaining('@'), findsNothing);
  });

  test('every hadith text source of the index is credited', () {
    final script = File('tools/midad_index/section.py').readAsStringSync();
    final names = RegExp(
      r"^    \d+: '(.+)',$",
      multiLine: true,
    ).allMatches(script).map((m) => m[1]!).toList();
    expect(names, hasLength(3));
    expect(MidadSourcesText.hadithTexts, names);
  });
}
