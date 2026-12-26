import 'package:flutter_test/flutter_test.dart';
import 'package:quran_library/quran_library.dart';

import 'package:alquranalkareem/presentation/screens/quran_page/quran.dart';

const _ayahUq = 10;

AyahModel _ayah({int page = 5}) => AyahModel(
  ayahUQNumber: _ayahUq,
  ayahNumber: 3,
  text: 'مَلِكِ يَوْمِ',
  ayaTextEmlaey: 'مالك يوم',
  juz: 1,
  page: page,
  surahNumber: 1,
);

QpcV4AyahLineBlock _line(List<(int uq, String glyphs, bool isEnd)> words) =>
    QpcV4AyahLineBlock(
      isCentered: false,
      segments: [
        for (final (uq, glyphs, isEnd) in words)
          QpcV4WordSegment(
            wordId: 1,
            ayahUq: uq,
            surahNumber: 1,
            ayahNumber: uq,
            wordNumber: 1,
            glyphs: glyphs,
            isAyahEnd: isEnd,
          ),
      ],
    );

String _glyphs(Map<int, List<QpcV4RenderBlock>> pages, {int page = 5}) =>
    riwayahSegmentsOf(
      _ayah(page: page),
      (p) => pages[p] ?? const [],
    ).map((s) => s.glyphs).join();

void main() {
  test('كلمات الآية وحدها من صفحتها', () {
    expect(
      _glyphs({
        5: [
          _line([(9, 'x', true), (_ayahUq, 'a', false)]),
          _line([(_ayahUq, 'b', true), (11, 'y', true)]),
        ],
      }),
      'ab',
    );
  });

  test('آية تكتمل في الصفحة التالية تُجمع من الصفحتين', () {
    expect(
      _glyphs({
        5: [
          _line([(_ayahUq, 'a', false)]),
        ],
        6: [
          _line([(_ayahUq, 'b', true)]),
        ],
      }),
      'ab',
    );
  });

  test('آية لم تكتمل كلماتها لا تُعرض ناقصة', () {
    final onlyStart = [
      _line([(_ayahUq, 'a', false)]),
    ];
    expect(_glyphs({5: onlyStart}), isEmpty);
    expect(_glyphs({604: onlyStart}, page: 604), isEmpty);
  });

  test('نص مشاركة التفسير يُكتب برسم الرواية في غير حفص', () {
    String share({required bool isHafs}) => buildTafsirShareText(
      ayah: _ayah(),
      surahName: 'الفاتحة',
      tafsirName: 'السعدي',
      tafsirBody: '-',
      isHafs: isHafs,
    );
    expect(share(isHafs: true), contains('﴿مالك يوم﴾'));
    expect(share(isHafs: false), contains('﴿مَلِكِ يَوْمِ﴾'));
  });
}
