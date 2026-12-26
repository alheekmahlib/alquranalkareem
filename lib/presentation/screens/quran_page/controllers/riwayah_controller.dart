part of '../quran.dart';

/// اختيار رواية المصحف من الإعدادات. التنزيل والعرض في المكتبة، وهنا ما
/// يخص واجهة التطبيق فقط.
class RiwayahController extends GetxController {
  static RiwayahController get instance =>
      GetInstance().putOrFind(() => RiwayahController());

  final QuranCtrl _quran = QuranCtrl.instance;

  /// أحجام ملفات الروايات بالميجابايت، لما لم يُنزّل بعد.
  final RxMap<QuranRecitation, int> sizesInMb = <QuranRecitation, int>{}.obs;

  @override
  void onInit() {
    super.onInit();
    _loadSizes();
  }

  Future<void> _loadSizes() async {
    for (final recitation in QuranRecitation.values) {
      if (!recitation.requiresDownload) continue;
      final bytes = await RiwayahFilesService.sizeOf(recitation);
      sizesInMb[recitation] = (bytes / 1e6).round();
    }
  }

  /// رواية منزّلة: تُعرض. غير منزّلة: تُنزّل ثم تُعرض. أثناء تنزيلها: يُلغى.
  Future<void> onRiwayahPressed(QuranRecitation recitation) async {
    final downloading = _quran.state.downloadingRecitation.value;
    if (downloading == recitation) return _quran.cancelRecitationDownload();
    if (!_quran.state.downloadedRecitations.contains(recitation)) {
      // تنزيل واحد في كل مرة.
      if (downloading != null) return;
      if (!await _quran.downloadRecitation(recitation)) {
        if (!_quran.isRecitationDownloadCancelled) {
          Get.context?.showCustomErrorSnackBar('riwayahDownloadFailed'.tr);
        }
        return;
      }
    }
    // التسميع لحفص وحده، وقد يُفتح أثناء التنزيل: تبقى الرواية جاهزة لتُختار.
    if (TasmeeCtrl.instance.state.isTasmeeMode.value) return;
    if (_quran.currentRecitation == recitation) return;
    await _quran.selectRecitation(recitation);
    _refreshSearchResults();
  }

  /// نتائج البحث الظاهرة آيات الرواية السابقة بأرقامها ورسمها.
  void _refreshSearchResults() {
    final search = QuranSearchController.instance;
    if (search.state.ayahList.isEmpty) return;
    search.search(search.state.searchTextEditing.text);
  }
}

extension RiwayahNameExtension on QuranRecitation {
  /// مفتاح ترجمة اسم الرواية.
  String get titleKey => switch (this) {
    QuranRecitation.hafsMushafTajweed => 'riwayahHafs',
    QuranRecitation.warsh => 'riwayahWarsh',
    QuranRecitation.qalun => 'riwayahQalun',
    QuranRecitation.shubah => 'riwayahShubah',
    QuranRecitation.douri => 'riwayahDouri',
  };
}

/// أسماء قرّاء الروايات في المكتبة عربية؛ تُستبدل بمفاتيح الترجمة نفسها التي
/// لقرّاء حفص. تُستدعى مرة واحدة قبل `QuranLibrary.init`.
void localizeRiwayahReaders() {
  const keys = {
    'عبد الباسط': 'reader1',
    'محمود الحصري': 'reader3',
    'علي الحذيفي': 'reader27',
  };
  for (final readers in [
    ...ReadersConstants.riwayahAyahReaders.values,
    ...ReadersConstants.riwayahSurahReaders.values,
  ]) {
    for (var i = 0; i < readers.length; i++) {
      final key = keys[readers[i].name];
      if (key != null) readers[i] = readers[i].copyWith(name: key);
    }
  }
}
