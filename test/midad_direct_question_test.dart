import 'dart:convert';
import 'dart:io';

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final cases =
      (jsonDecode(
                File(
                  'test/fixtures/midad/direct_questions.json',
                ).readAsStringSync(),
              )
              as List)
          .cast<Map<String, dynamic>>();

  for (final expected in cases) {
    test('«${expected['q']}»', () {
      final question = DirectQuestion.tryParse(expected['q'] as String);
      if (!expected.containsKey('kind')) {
        expect(
          question,
          isNull,
          reason: '${question?.surah}:${question?.ayah} ${question?.sources}',
        );
        return;
      }
      expect(question, isNotNull);
      expect(question!.surah, expected['surah']);
      expect(question.ayah, expected['ayah']);
      expect(question.isTafsir, expected['kind'] == 'tafsir');
      expect(question.sources, expected['sources']);
      expect(question.isOutOfRange, expected['outOfRange'] ?? false);
    });
  }

  test('every surah is found by its own name', () {
    var ayahs = 0;
    for (var surah = 1; surah <= 114; surah++) {
      final name = surahReference(surah)!;
      final last = DirectQuestion.tryParse('آخر آية من $name');
      expect(last?.surah, surah, reason: name);
      expect(DirectQuestion.tryParse('تفسير الآية 3 من $name')?.surah, surah);
      ayahs += last!.ayahCount;
    }
    expect(ayahs, 6236);
  });
}
