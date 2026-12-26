import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:get/get.dart';
import 'package:network_kit/network_kit.dart'
    show DownloadLocation, DownloadRequest, DownloadState;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:quran_library/quran_library.dart';

import 'app_downloads.dart';
import 'ayah_audio_share_service.dart';

/// ملف آية من دفعة: رابطه، ومساره في مجلد المستندات كما تحسبه `quran_library`،
/// ورقم الآية في المصحف.
typedef AyahFile = ({String url, String path, int ayahUQNumber});

/// آية في دفعة وحالة تنزيلها.
class _BatchAyah {
  _BatchAyah(this.file);

  final AyahFile file;

  /// يكتمل بـ null عند النجاح، وبالخطأ عند الفشل.
  Completer<Object?> result = Completer();

  /// تنزيل Dio الجاري، أو null إن لم يكن جاريًا أو كان عند النظام.
  CancelToken? direct;
  bool saved = false;
}

/// منزّل صوت السور والآيات الذي تستعمله `quran_library` بدل Dio.
///
/// - سورة كاملة: عبر خدمة النظام مع إشعار، فتكتمل إن خرج المستخدم.
/// - آيات سورة من مدير التحميل: تطلبها المكتبة واحدة بعد أخرى، ويسبق كل طلب
///   منها HEAD بطيء. لذا تُنزَّل [_parallel] منها معًا إلى مكانها النهائي،
///   فتتخطى المكتبة ما سبقها. والتطبيق مفتوح تُنزَّل عبر Dio: خدمة iOS تمرّرها
///   كلها في اتصال واحد أبطأ مرات. ولحظة الخروج يستلم النظام الباقي، ثم يعود
///   إلى Dio عند الرجوع.
/// - آية مفردة أو الحفظ أثناء الاستماع: عبر Dio، لأن iOS يؤجّل تنزيلات النظام
///   التي تُطلب والتطبيق في الخلفية.
///
/// ```dart
/// QuranLibrary.audioDownloader = AudioDownloads().download;
/// ```
class AudioDownloads {
  AudioDownloads({
    Future<List<AyahFile>> Function()? missingAyahs,
    void Function(AyahFile ayah)? onAyahSaved,
    ({String path, String name}) Function(String url)? surahInfo,
    Future<Directory> Function()? documents,
    Dio? dio,
  }) : _missingAyahs = missingAyahs ?? _missingAyahsOfSurah,
       _onAyahSaved = onAyahSaved ?? _markSaved,
       _surahInfo = surahInfo ?? _currentReaderSurah,
       _documents = documents ?? getApplicationDocumentsDirectory,
       _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 20),
               receiveTimeout: const Duration(seconds: 45),
             ),
           );

  /// آيات السورة التي يحمّلها مدير التحميل الآن وليست على الجهاز.
  final Future<List<AyahFile>> Function() _missingAyahs;
  final void Function(AyahFile ayah) _onAyahSaved;

  /// مسار ملف السورة في مجلد المستندات، واسمها في الإشعار.
  final ({String path, String name}) Function(String url) _surahInfo;
  final Future<Directory> Function() _documents;
  final Dio _dio;

  /// عدد الآيات التي تُنزّل معًا والتطبيق مفتوح.
  static const int _parallel = 8;

  /// آيات الدفعة الجارية حسب روابطها.
  final Map<String, _BatchAyah> _batch = {};

  /// ما لم يبدأ تنزيله منها، بترتيبه.
  final List<_BatchAyah> _waiting = [];

  /// ما ينزّله Dio الآن.
  final Set<_BatchAyah> _direct = {};

  /// ما استلمه النظام، حسب معرّف التحميل.
  final Map<String, _BatchAyah> _system = {};
  Future<void> _handOver = Future.value();
  bool _inBackground = false;
  StreamSubscription<DownloadState>? _updates;
  AppLifecycleListener? _lifecycle;
  int _singleCount = 0;

  /// ينزّل [url] ويُرجع مسار الملف. يرمي عند الفشل أو الإلغاء.
  Future<String> download(
    String url, {
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (isSurahUrl(url)) {
      final surah = _surahInfo(url);
      final file = await AppDownloads.downloadFile(
        _request(
          url,
          surah.path,
          DownloadGroups.surahAudio,
          displayName: surah.name,
        ),
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
      // بفواصل المكتبة نفسها (على ويندوز): إن رأت مسارًا مختلفًا حذفت الملف
      // لتنقل إليه نفسه.
      return file.path.replaceRange(
        file.path.length - surah.path.length,
        null,
        surah.path,
      );
    }

    final ayah = await _batchAyah(url);
    if (ayah == null) return _downloadSingle(url, onProgress, cancelToken);
    // لا بعد فشل الطلب: قد يُلغى الرمز بين آيتين، بعد اكتمال آيته.
    cancelToken?.whenCancel.then((_) => _cancelBatch());
    if (await ayah.result.future case final Object error) throw error;
    return _pathOf(ayah);
  }

  /// ملفات السور مسمّاة برقمها من ثلاث خانات (`002.mp3`). ومصدر الآيات الأول
  /// يسمّي الآية برقمها العام، وقد يكون من ثلاث خانات أيضًا.
  static bool isSurahUrl(String url) =>
      !url.startsWith(ReadersConstants.ayahs1stSource) &&
      RegExp(r'/\d{3}\.mp3$').hasMatch(url);

  /// آية الدفعة الجارية ذات الرابط [url]، أو من دفعة جديدة تبدأ بها، أو null
  /// إن لم تكن من سورة يحمّلها مدير التحميل.
  Future<_BatchAyah?> _batchAyah(String url) async {
    final known = _batch[url];
    if (known != null) {
      final coming =
          _waiting.contains(known) ||
          _direct.contains(known) ||
          _system.containsValue(known);
      if (coming || known.saved && await File(await _pathOf(known)).exists()) {
        return known;
      }
    }
    // سورة أخرى، أو دفعة توقفت بعد فشل، أو حُذفت ملفاتها: ابدأ بما ينقص الآن.
    final files = await _missingAyahs();
    if (!files.any((file) => file.url == url)) return null;
    await _cancelBatch();
    for (final file in files) {
      _batch[file.url] = _BatchAyah(file);
    }
    _waiting.addAll(_batch.values);
    _updates ??= AppDownloads.service.updates.listen(_onSystemUpdate);
    // سطح المكتب لا يعلّق التطبيق حين تفقد نافذته التركيز.
    if (defaultTargetPlatform
        case TargetPlatform.iOS || TargetPlatform.android) {
      // عند inactive لا paused: ما يُطلب بعد دخول الخلفية يؤجّله iOS.
      _lifecycle ??= AppLifecycleListener(
        onInactive: _toSystem,
        onResume: _fromSystem,
      );
    }
    _fill();
    return _batch[url];
  }

  void _fill() {
    if (_inBackground) return;
    while (_direct.length < _parallel && _waiting.isNotEmpty) {
      unawaited(_downloadDirect(_waiting.removeAt(0)));
    }
  }

  Future<void> _downloadDirect(_BatchAyah ayah) async {
    final token = ayah.direct = CancelToken();
    _direct.add(ayah);
    Object? error;
    try {
      final path = await _pathOf(ayah);
      // قد يكون النظام أكمله قبيل العودة إلى التطبيق.
      if (!await File(path).exists()) {
        // لاحقة غير `.part`: المكتبة تحذف ملفها المؤقت قبل أن تطلب الآية.
        final part = File('$path.batch');
        await _dio.download(ayah.file.url, part.path, cancelToken: token);
        await part.rename(path);
      }
    } catch (e) {
      error = e;
    }
    // أُلغيت الدفعة أو استلمها النظام.
    if (token.isCancelled) return;
    _direct.remove(ayah);
    _finish(ayah, error);
    _fill();
  }

  void _finish(_BatchAyah ayah, Object? error) {
    ayah.saved = error == null;
    ayah.result.complete(error);
    if (error == null) {
      _onAyahSaved(ayah.file);
    } else {
      // لا فائدة من طلب البقية بلا شبكة. إن طلبت المكتبة آية بدأت دفعة جديدة.
      _waiting.clear();
    }
  }

  void _toSystem() {
    if (_inBackground) return;
    _inBackground = true;
    final ayahs = [..._direct, ..._waiting];
    for (final ayah in _direct) {
      ayah.direct!.cancel();
    }
    _direct.clear();
    _waiting.clear();
    final requests = [for (final ayah in ayahs) _ayahRequest(ayah)];
    for (final (i, request) in requests.indexed) {
      _system[request.id] = ayahs[i];
    }
    _handOver = Future.wait(requests.map(AppDownloads.service.enqueue));
  }

  Future<void> _fromSystem() async {
    _inBackground = false;
    // حتى لا يسبق الإلغاءُ التسليمَ.
    await _handOver;
    if (_inBackground) return;
    final ayahs = Map.of(_system);
    _system.clear();
    _waiting.insertAll(0, ayahs.values);
    await Future.wait(ayahs.keys.map(AppDownloads.service.cancel));
    _fill();
  }

  void _onSystemUpdate(DownloadState state) {
    if (!state.status.isFinal) return;
    final ayah = _system.remove(state.id);
    if (ayah == null) return;
    _finish(
      ayah,
      state.isCompleted
          ? null
          : DioException(
              requestOptions: RequestOptions(path: ayah.file.url),
              error: state.error,
              message: 'Download failed: ${state.status.name}',
            ),
    );
  }

  /// يوقف الدفعة ويُبقي ما اكتمل منها.
  Future<void> _cancelBatch() async {
    final ayahs = _batch.values.toList();
    final ids = _system.keys.toList();
    for (final ayah in _direct) {
      ayah.direct!.cancel();
    }
    _batch.clear();
    _waiting.clear();
    _direct.clear();
    _system.clear();
    for (final ayah in ayahs) {
      if (ayah.result.isCompleted) continue;
      ayah.result.complete(
        DioException(
          requestOptions: RequestOptions(path: ayah.file.url),
          type: DioExceptionType.cancel,
        ),
      );
    }
    await _handOver;
    await Future.wait(ids.map(AppDownloads.service.cancel));
  }

  /// المسار كما تحسبه المكتبة.
  Future<String> _pathOf(_BatchAyah ayah) async =>
      p.join((await _documents()).path, ayah.file.path);

  Future<String> _downloadSingle(
    String url,
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  ) async {
    final folder = await getTemporaryDirectory();
    // اسم مختلف لكل طلب: قد تُطلب الآية نفسها من موضعين معًا.
    final path = p.join(folder.path, 'ayah_audio', '${_singleCount++}.mp3');
    await downloadAyahAudio(
      _dio,
      url,
      path,
      cancelToken: cancelToken,
      onReceiveProgress: onProgress == null
          ? null
          : (received, total) {
              if (total > 0) onProgress(received / total);
            },
    );
    return path;
  }

  static DownloadRequest _ayahRequest(_BatchAyah ayah) =>
      _request(ayah.file.url, ayah.file.path, DownloadGroups.ayahAudio);

  /// [path] المسار الذي تتوقعه المكتبة، فيظهر الملف محمّلًا فيها حتى إن اكتمل
  /// والتطبيق مغلق.
  static DownloadRequest _request(
    String url,
    String path,
    String group, {
    String? displayName,
  }) => DownloadRequest(
    id: '${group}_${path.replaceAll('/', '_')}',
    url: url,
    fileName: p.url.basename(path),
    directory: p.url.dirname(path),
    location: DownloadLocation.applicationDocuments,
    group: group,
    displayName: displayName,
  );

  static ({String path, String name}) _currentReaderSurah(String url) {
    final number = int.parse(p.url.basenameWithoutExtension(url));
    final surah = QuranCtrl.instance.surahs[number - 1];
    final reader = AudioCtrl.instance.state.surahReaderNamePath;
    return (
      path: '$reader${p.url.basename(url)}',
      name: Get.locale?.languageCode == 'ar'
          ? surah.arabicName
          : surah.englishName,
    );
  }

  static void _markSaved(AyahFile ayah) {
    AudioCtrl.instance
      ..state.ayahsDownloadStatus[ayah.ayahUQNumber] = true
      ..update(['ayahDownloadManager']);
  }

  static Future<List<AyahFile>> _missingAyahsOfSurah() async {
    final state = AudioCtrl.instance.state;
    final surahNumber = state.currentDownloadingAyahSurahNumber.value;
    if (surahNumber < 1) return const [];
    final reader =
        ReadersConstants.activeAyahReaders[state.ayahReaderIndex.value];
    final folder = await getApplicationDocumentsDirectory();
    final ayahs = <AyahFile>[];
    for (final ayah in QuranCtrl.instance.surahs[surahNumber - 1].ayahs) {
      final path = ayahAudioFileName(
        reader,
        surahNumber: surahNumber,
        ayahNumber: ayah.ayahNumber,
        ayahUQNumber: ayah.ayahUQNumber,
      );
      final file = File(p.join(folder.path, path));
      if (await file.exists() && await file.length() > 0) continue;
      ayahs.add((
        url: reader.ayahUrl(path),
        path: path,
        ayahUQNumber: ayah.ayahUQNumber,
      ));
    }
    return ayahs;
  }
}
