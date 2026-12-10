part of '../surah_audio.dart';

/// كونترولر مخصص لشاشة AudioSurahWithAyahs
/// يدير دورة حياة تتبع الـ segments (تهيئة عند الفتح، تنظيف عند الإغلاق)
class AudioSurahWithAyahsController extends GetxController {
  final _surahCtrl = AudioCtrl.instance;
  final segState = SurahAudioState();

  /// يعيد التهيئة عند تغيير القارئ من داخل الشاشة
  Worker? _readerWorker;

  /// رقم آخر تهيئة: يُلغي نتيجة تهيئة أقدم إن تغيّر القارئ أثناءها
  int _initGeneration = 0;

  @override
  void onInit() {
    super.onInit();
    _initSegments();
    _readerWorker = ever<int>(
      _surahCtrl.state.surahReaderIndex,
      (_) => _initSegments(),
    );
  }

  Future<void> _initSegments() async {
    final generation = ++_initGeneration;

    // أوقف تتبّع القارئ السابق وامسح آيته وكلمته
    _surahCtrl.disableSegmentTracking();
    segState.currentSegmentAyahNumber.value = null;
    segState.currentSegmentWordIndex.value = null;

    await _surahCtrl.initSegmentsForCurrentReader();
    if (generation != _initGeneration || isClosed) return;

    _surahCtrl.enableSegmentTracking(
      _surahCtrl.state.currentAudioListSurahNum.value,
    );
  }

  @override
  void onClose() {
    _readerWorker?.dispose();
    _surahCtrl.disableSegmentTracking();
    super.onClose();
  }
}
