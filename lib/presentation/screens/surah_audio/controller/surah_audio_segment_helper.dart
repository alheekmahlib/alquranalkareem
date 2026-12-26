part of '../surah_audio.dart';

/// extension لإدارة segments (تتبع الآية الحالية أثناء تشغيل السورة)
extension SurahAudioSegmentHelper on AudioCtrl {
  SurahAudioState get _segState => SurahAudioState();

  /// التوقيتات مسجّلة لقرّاء حفص بفهارسهم، ولا تصلح لقرّاء رواية أخرى.
  bool _hasSegments(int readerIndex) =>
      QuranCtrl.instance.isHafs &&
      SegmentRepository.instance.hasSegments(readerIndex);

  /// تهيئة segments للقارئ الحالي — يُستدعى عند بدء التشغيل أو تغيير القارئ
  Future<void> initSegmentsForCurrentReader() async {
    final readerIndex = state.surahReaderIndex.value;
    final repo = SegmentRepository.instance;

    if (!_hasSegments(readerIndex)) {
      _segState.isSegmentsAvailable.value = false;
      _segState.currentSegmentAyahNumber.value = null;
      _segState.currentSegmentSurahNumber.value = null;
      return;
    }

    _segState.isSegmentsAvailable.value = true;

    // إذا كان محمّلاً مسبقاً لا نعيد التحميل
    if (repo.isLoaded(readerIndex)) return;

    _segState.isSegmentsLoading.value = true;
    await repo.preloadSegments(readerIndex);
    _segState.isSegmentsLoading.value = false;
  }

  /// تفعيل تتبع الموضع لتحديث رقم الآية الحالية
  void enableSegmentTracking(int surahNumber) {
    disableSegmentTracking();

    final readerIndex = state.surahReaderIndex.value;
    final repo = SegmentRepository.instance;

    if (!_hasSegments(readerIndex) || !repo.isLoaded(readerIndex)) return;

    _segState.currentSegmentSurahNumber.value = surahNumber;

    // تخزين مؤقت لبيانات السورة لتفادي إعادة البناء كل مرة
    SurahSegmentsData? cachedSurahData;
    int? lastSurah;
    // رقم السورة الجاري جلبها: يمنع إطلاق جلبات متوازية من أحداث الموضع
    int? fetchingSurah;

    Future<void> loadSurah(int surah) async {
      fetchingSurah = surah;
      final data = await repo.getSegmentsForSurah(readerIndex, surah);
      // تجاهل النتيجة إن تغيّرت السورة أثناء الجلب
      if (fetchingSurah != surah) return;
      fetchingSurah = null;
      cachedSurahData = data;
      lastSurah = surah;
      _segState.currentSegmentSurahNumber.value = surah;
    }

    _segState.segmentPositionSubscription = state.audioPlayer.positionStream
        .listen((position) {
          final currentSurah = state.currentAudioListSurahNum.value;

          // أعد الجلب إذا تغيرت السورة (مرة واحدة، حتى لو فشل الجلب)
          if (lastSurah != currentSurah) {
            if (fetchingSurah != currentSurah) {
              cachedSurahData = null;
              loadSurah(currentSurah);
            }
            return;
          }

          final data = cachedSurahData;
          if (data == null) return;

          // في الفجوات (null) تبقى الآية والكلمة الأخيرتان مضاءتين
          final entry = data.entryAt(position.inMilliseconds);
          if (entry == null) return;

          if (entry.ayah != _segState.currentSegmentAyahNumber.value) {
            _segState.currentSegmentAyahNumber.value = entry.ayah;
          }
          if (entry.word > 0 &&
              entry.word != _segState.currentSegmentWordIndex.value) {
            _segState.currentSegmentWordIndex.value = entry.word;
          }
        });
  }

  /// تعطيل تتبع الموضع
  void disableSegmentTracking() {
    _segState.segmentPositionSubscription?.cancel();
    _segState.segmentPositionSubscription = null;
  }

  /// تحديث segments عند تغيير السورة (مثلاً الانتقال التلقائي للسورة التالية)
  void updateSegmentSurah(int surahNumber) {
    _segState.currentSegmentSurahNumber.value = surahNumber;
    _segState.currentSegmentAyahNumber.value = null;
    _segState.currentSegmentWordIndex.value = null;
  }
}
