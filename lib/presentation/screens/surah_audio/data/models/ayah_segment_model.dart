/// إدخال توقيت واحد: كلمة في آية بين لحظتين (بالمللي ثانية من بداية الملف)
///
/// الكلمة المكرّرة في التلاوة (إعادة القارئ لمقطع) تظهر كإدخال مستقل آخر.
class TimingEntry {
  final int ayah;
  final int word;
  final int startMs;
  final int endMs;

  const TimingEntry({
    required this.ayah,
    required this.word,
    required this.startMs,
    required this.endMs,
  });

  @override
  String toString() => 'TimingEntry($ayah:$word, $startMs-$endMs)';
}

/// نموذج بيانات توقيت آية واحدة ضمن ملف segments (صيغة GitHub)
class AyahSegmentModel {
  final int surahNumber;
  final int ayahNumber;
  final int timestampFrom;
  final int timestampTo;
  final int durationMs;

  /// توقيت الكلمات: كل عنصر [wordIndex, startMs, endMs]
  final List<List<int>> wordSegments;

  const AyahSegmentModel({
    required this.surahNumber,
    required this.ayahNumber,
    required this.timestampFrom,
    required this.timestampTo,
    required this.durationMs,
    required this.wordSegments,
  });

  /// يفك المفتاح "2:6" ويبني الكائن من JSON
  factory AyahSegmentModel.fromJson(String key, Map<String, dynamic> json) {
    final parts = key.split(':');
    final surah = int.parse(parts[0]);
    final ayah = int.parse(parts[1]);

    final rawSegments = json['segments'] as List<dynamic>? ?? [];
    final wordSegments = rawSegments
        .map(
          (s) => (s as List<dynamic>).map((e) => (e as num).toInt()).toList(),
        )
        .toList();

    return AyahSegmentModel(
      surahNumber: surah,
      ayahNumber: ayah,
      timestampFrom: (json['timestamp_from'] as num).toInt(),
      timestampTo: (json['timestamp_to'] as num).toInt(),
      durationMs: (json['duration_ms'] as num).toInt(),
      wordSegments: wordSegments,
    );
  }
}

/// بيانات توقيت سورة واحدة بصيغة موحّدة لكل المصادر
///
/// قائمة مسطّحة مرتّبة حسب البداية، يُبحث فيها بحثاً ثنائياً.
class SurahSegmentsData {
  final int surahNumber;

  /// كل الإدخالات مرتّبة تصاعدياً حسب [TimingEntry.startMs]
  final List<TimingEntry> entries;

  /// أكبر نهاية حتى كل فهرس (لدعم الإدخالات المتداخلة كالإدغام)
  final List<int> _maxEndUpTo;

  SurahSegmentsData({
    required this.surahNumber,
    required List<TimingEntry> entries,
  }) : entries = List.unmodifiable(
         [...entries]..sort((a, b) => a.startMs.compareTo(b.startMs)),
       ),
       _maxEndUpTo = [] {
    var maxEnd = -1;
    for (final e in this.entries) {
      if (e.endMs > maxEnd) maxEnd = e.endMs;
      _maxEndUpTo.add(maxEnd);
    }
  }

  /// من صيغة GitHub: آيات بنطاقات وكلمات `[wordIndex, start, end]`
  factory SurahSegmentsData.fromAyahSegments(
    int surahNumber,
    Iterable<AyahSegmentModel> ayahs,
  ) {
    final entries = <TimingEntry>[];
    for (final ayah in ayahs) {
      if (ayah.wordSegments.isEmpty) {
        // لا كلمات: نحتفظ بالآية كاملة حتى يبقى تتبّع الآية يعمل
        entries.add(
          TimingEntry(
            ayah: ayah.ayahNumber,
            word: 0,
            startMs: ayah.timestampFrom,
            endMs: ayah.timestampTo,
          ),
        );
        continue;
      }
      for (final seg in ayah.wordSegments) {
        if (seg.length < 3) continue;
        entries.add(
          TimingEntry(
            ayah: ayah.ayahNumber,
            word: seg[0],
            startMs: seg[1],
            endMs: seg[2],
          ),
        );
      }
    }
    return SurahSegmentsData(surahNumber: surahNumber, entries: entries);
  }

  /// من استجابة mp3quran v4 word-timings (`data`):
  /// `words: [[ayah, word_position, start_ms, end_ms, occurrence], ...]`
  ///
  /// تُحفظ كل الإدخالات (ومنها التكرارات)، وتُستبعد البسملة (0) والاستعاذة (-1).
  factory SurahSegmentsData.fromMp3Quran(Map<String, dynamic> data) {
    final surah = (data['surah'] as num).toInt();
    final rawWords = data['words'] as List<dynamic>? ?? const [];
    final entries = <TimingEntry>[];
    for (final raw in rawWords) {
      final w = raw as List<dynamic>;
      if (w.length < 4) continue;
      final ayah = (w[0] as num).toInt();
      if (ayah <= 0) continue;
      entries.add(
        TimingEntry(
          ayah: ayah,
          word: (w[1] as num).toInt(),
          startMs: (w[2] as num).toInt(),
          endMs: (w[3] as num).toInt(),
        ),
      );
    }
    return SurahSegmentsData(surahNumber: surah, entries: entries);
  }

  /// الإدخال المسموع عند [positionMs] (`startMs <= t < endMs`)، أو null في الفجوات.
  ///
  /// عند التداخل يُرجَع آخر إدخال بدأ (الكلمة الأحدث).
  TimingEntry? entryAt(int positionMs) {
    if (entries.isEmpty) return null;

    // آخر فهرس بدايته <= الموضع
    var lo = 0, hi = entries.length - 1, idx = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (entries[mid].startMs <= positionMs) {
        idx = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }

    // نرجع للخلف ما دام هناك إدخال سابق قد يغطي الموضع
    for (var i = idx; i >= 0 && _maxEndUpTo[i] > positionMs; i--) {
      if (positionMs < entries[i].endMs) return entries[i];
    }
    return null;
  }
}
