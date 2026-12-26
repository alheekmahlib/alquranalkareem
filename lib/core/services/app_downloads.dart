import 'dart:developer';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:network_kit/network_kit.dart';
import 'package:quran_library/quran_library.dart' show TasmeeModelService;

/// مجموعات التحميل في التطبيق؛ تُستخدم لتجميع الإشعارات والحالات.
abstract final class DownloadGroups {
  static const String books = 'books';
  static const String aiSearch = 'ai_search';
  static const String narrators = 'narrators';
  static const String tasmee = 'tasmee';

  static const String surahAudio = 'surah_audio';

  /// آيات سورة قد تبلغ 286 ملفًا، فلا إشعار لكل منها.
  static const String ayahAudio = 'ayah_audio';

  /// المجموعات التي لها إشعارات.
  static const List<String> all = [
    books,
    aiSearch,
    narrators,
    tasmee,
    surahAudio,
  ];
}

/// نقطة الربط بين التطبيق وخدمة التحميل في الخلفية من `network_kit`.
abstract final class AppDownloads {
  static bool _permissionAsked = false;

  static DownloadService get service => Get.find<DownloadService>();

  /// تُستدعى مرة في `main`. لا تُوقف تشغيل التطبيق إن فشلت.
  static Future<void> init() async {
    final service = DownloadService();
    Get.put(service, permanent: true);
    Get.put(DownloadController(service: service), permanent: true);
    try {
      await service.init();
    } catch (e) {
      log('DownloadService init failed: $e', name: 'AppDownloads');
    }
    // نموذج التسميع (73MB) يُحمَّل عبر الخدمة بدل Dio داخل quran_library.
    TasmeeModelService.defaultDownloader = _downloadTasmeeModel;
  }

  /// يحمّل [request] وينتظر اكتماله ثم يُرجع الملف.
  ///
  /// يستمر التحميل إن خرج المستخدم من التطبيق، ويكمل من حيث توقف إن انقطع،
  /// وإن كان الملف محمّلًا سابقًا يُرجَع فورًا. يرمي `DioException` من نوع
  /// cancel عند الإلغاء عبر [cancelToken]، ومن نوع آخر عند الفشل، ليبقى
  /// السلوك مطابقًا لاستدعاءات Dio السابقة.
  static Future<File> downloadFile(
    DownloadRequest request, {
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    DioException cancelled() => DioException(
      requestOptions: RequestOptions(path: request.url),
      type: DioExceptionType.cancel,
    );
    if (cancelToken?.isCancelled ?? false) throw cancelled();
    final service = AppDownloads.service;
    cancelToken?.whenCancel.then((_) => service.cancel(request.id));

    // إذن الإشعارات لا يُطلب لتحميل لا إشعار له.
    if (DownloadGroups.all.contains(request.group)) await prepare();
    final result = await service.download(
      request,
      onUpdate: (state) => onProgress?.call(state.progress),
    );
    if (result.status == DownloadStatus.canceled ||
        (cancelToken?.isCancelled ?? false)) {
      throw cancelled();
    }
    if (!result.isCompleted) {
      throw DioException(
        requestOptions: RequestOptions(path: request.url),
        type: result.status == DownloadStatus.notFound
            ? DioExceptionType.badResponse
            : DioExceptionType.unknown,
        error: result.error,
        message: 'Download failed: ${result.status.name}',
      );
    }
    onProgress?.call(1.0);
    return File(await service.filePath(request));
  }

  static Future<String> _downloadTasmeeModel(
    String url, {
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    // آخر جزأين من الرابط (وسم الإصدار واسم الملف): تغيّر الإصدار لا يعيد
    // استخدام ملف قديم بقي في مجلد التحميل.
    final segments = Uri.parse(
      url,
    ).pathSegments.where((p) => p.isNotEmpty).toList();
    final fileName = segments
        .skip(segments.length > 2 ? segments.length - 2 : 0)
        .join('_');
    final file = await downloadFile(
      DownloadRequest(
        id: 'tasmee_model',
        url: url,
        fileName: fileName,
        directory: 'tasmee_downloads',
        group: DownloadGroups.tasmee,
        displayName: 'tasmeeDownloadingModel'.tr,
      ),
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    return file.path;
  }

  /// تُستدعى قبل كل تحميل يبدأه المستخدم: تحدّث نصوص الإشعارات بلغة
  /// التطبيق الحالية، وتطلب إذن الإشعارات أول مرة فقط وفي سياق الضغط على
  /// زر التحميل. رفض الإذن لا يمنع التحميل، بل يخفي الإشعار فقط.
  static Future<void> prepare() async {
    final notifications = DownloadNotifications(
      running: DownloadNotificationText(
        'downloading'.tr,
        '{displayName} {progress}',
      ),
      complete: DownloadNotificationText(
        'downloadCompleted'.tr,
        '{displayName}',
      ),
      error: DownloadNotificationText('downloadError'.tr, '{displayName}'),
      paused: DownloadNotificationText('downloadPaused'.tr, '{displayName}'),
    );
    service.setNotifications({
      for (final group in DownloadGroups.all) group: notifications,
    });

    if (_permissionAsked) return;
    _permissionAsked = true;
    try {
      await service.requestNotificationPermission();
    } catch (e) {
      log('Notification permission request failed: $e', name: 'AppDownloads');
    }
  }
}
