import 'package:alquranalkareem/core/utils/constants/segment_constants.dart';
import 'package:alquranalkareem/presentation/screens/surah_audio/data/models/ayah_segment_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SurahSegmentsData.fromMp3Quran', () {
    final data = SurahSegmentsData.fromMp3Quran({
      'surah': 2,
      'words': [
        [-1, 1, 0, 900, 1], // استعاذة
        [0, 1, 1000, 2000, 1], // بسملة
        [1, 1, 2500, 3000, 1],
        [2, 1, 3200, 3600, 1],
        [2, 2, 3600, 4000, 1],
        [2, 1, 4200, 4600, 2], // تكرار
        [2, 2, 4500, 5000, 2], // تداخل (إدغام)
      ],
    });

    test('drops istiadhah and basmalah, keeps repeats', () {
      expect(data.surahNumber, 2);
      expect(data.entries.length, 5);
      expect(data.entries.where((e) => e.ayah <= 0), isEmpty);
    });

    test('finds entry by position with half-open ranges', () {
      expect(data.entryAt(2500)?.ayah, 1);
      expect(data.entryAt(3599)?.word, 1);
      expect(data.entryAt(3600)?.word, 2);
    });

    test('returns null in gaps and outside the range', () {
      expect(data.entryAt(500), isNull);
      expect(data.entryAt(1500), isNull); // كانت بسملة: مستبعدة
      expect(data.entryAt(3100), isNull);
      expect(data.entryAt(4100), isNull);
      expect(data.entryAt(9000), isNull);
    });

    test('repeated word is found again on its second occurrence', () {
      final e = data.entryAt(4300)!;
      expect((e.ayah, e.word), (2, 1));
    });

    test('overlap prefers the most recent start, then falls back', () {
      expect(data.entryAt(4550)?.word, 2);
      expect(data.entryAt(4700)?.word, 2);
    });
  });

  group('SurahSegmentsData.fromAyahSegments (GitHub)', () {
    test('flattens word segments like the old lookup', () {
      final ayahs = [
        AyahSegmentModel.fromJson('1:2', {
          'timestamp_from': 6000,
          'timestamp_to': 9000,
          'duration_ms': 3000,
          'segments': [
            [1, 6000, 7000],
            [2, 7050, 9000],
          ],
        }),
        AyahSegmentModel.fromJson('1:1', {
          'timestamp_from': 0,
          'timestamp_to': 5000,
          'duration_ms': 5000,
          'segments': [
            [1, 0, 1110],
            [2, 1160, 1750],
          ],
        }),
      ];
      final data = SurahSegmentsData.fromAyahSegments(1, ayahs);
      expect(data.entries.first.ayah, 1, reason: 'sorted by start');
      expect(data.entryAt(1200)?.word, 2);
      expect(data.entryAt(6500)?.ayah, 2);
      expect(data.entryAt(6500)?.word, 1);
      expect(data.entryAt(7020), isNull); // فجوة بين الكلمتين
      expect(data.entryAt(7050)?.word, 2);
    });

    test('ayah without words still tracks the ayah', () {
      final data = SurahSegmentsData.fromAyahSegments(1, [
        AyahSegmentModel.fromJson('1:3', {
          'timestamp_from': 100,
          'timestamp_to': 200,
          'duration_ms': 100,
          'segments': [],
        }),
      ]);
      expect(data.entryAt(150)?.ayah, 3);
      expect(data.entryAt(150)?.word, 0);
    });
  });

  group('SegmentConstants', () {
    test('sources do not overlap', () {
      final both = SegmentConstants.segmentReaders.keys.toSet().intersection(
        SegmentConstants.mp3quranReaders.keys.toSet(),
      );
      expect(both, isEmpty);
    });

    test('mp3quran urls and cache paths', () {
      expect(
        SegmentConstants.mp3quranWordTimingsUrl(3, 2),
        'https://api.mp3quran.net/v4/recitations/ahmad-ajmi/r1/surahs/2/word-timings',
      );
      expect(
        SegmentConstants.mp3quranLocalPath(17, 7),
        'mp3q/maher-muaiqly_r3/007.json',
      );
      expect(SegmentConstants.hasSegments(0), isTrue);
      expect(SegmentConstants.isMp3Quran(0), isFalse);
      expect(SegmentConstants.isMp3Quran(21), isTrue);
    });
  });
}
