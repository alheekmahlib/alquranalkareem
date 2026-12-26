import 'package:flutter_test/flutter_test.dart';
import 'package:quran_library/quran_library.dart';

import 'package:alquranalkareem/presentation/screens/quran_page/quran.dart';

AyahModel _ayah(int uq, int first, int last) => AyahModel(
  ayahUQNumber: uq,
  ayahNumber: uq,
  text: '',
  ayaTextEmlaey: '',
  juz: 1,
  page: 1,
  surahNumber: 1,
  hafsFirstUQ: first,
  hafsLastUQ: last,
);

void main() {
  // آية تجمع آيتين من حفص (3 تقابل 4-5)، وآية من حفص مقسومة (6 في 4 و5).
  final ayahs = [
    _ayah(1, 2, 2),
    _ayah(2, 3, 3),
    _ayah(3, 4, 5),
    _ayah(4, 6, 6),
    _ayah(5, 6, 6),
  ];

  test('نطاق محفوظ بعدّ حفص يُحوّل إلى آيات الرواية المعروضة', () {
    final range = ayahRangeOfHafs(ayahs, 3, 5)!;
    expect(range.first.ayahUQNumber, 2);
    expect(range.last.ayahUQNumber, 3);
  });

  test('آية حفص المقسومة تنتهي بآخر أجزائها، والبسملة تقابل أول آية', () {
    final range = ayahRangeOfHafs(ayahs, 1, 6)!;
    expect(range.first.ayahUQNumber, 1);
    expect(range.last.ayahUQNumber, 5);
  });

  test('نطاق لا يقابله شيء يُرجع null', () {
    expect(ayahRangeOfHafs(ayahs, 40, 50), isNull);
  });

  test('الآية الجامعة تطابق كل آيات حفص التي تقابلها فقط', () {
    expect(ayahs[2].matchesHafsUq(4), isTrue);
    expect(ayahs[2].matchesHafsUq(5), isTrue);
    expect(ayahs[2].matchesHafsUq(6), isFalse);
  });

  test('في حفص تقابل كل آية نفسها', () {
    final hafs = AyahModel(
      ayahUQNumber: 9,
      ayahNumber: 2,
      text: '',
      ayaTextEmlaey: '',
      juz: 1,
      page: 2,
    );
    expect(hafs.matchesHafsUq(9), isTrue);
    expect(hafs.matchesHafsUq(8), isFalse);
  });
}
