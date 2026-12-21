import 'dart:async';

import 'package:alquranalkareem/core/services/app_downloads.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:network_kit/network_kit.dart' hide CancelToken, DioException;

/// خدمة وهمية تُرجع حالة نهائية محددة دون قنوات المنصة.
class _FakeDownloadService extends DownloadService {
  _FakeDownloadService(this.result, {this.hold = false});

  final DownloadStatus result;

  /// يُبقي التحميل معلّقًا حتى يُستدعى [cancel] (لمحاكاة الإلغاء).
  final bool hold;
  final List<String> cancelled = [];
  final Completer<DownloadState> _held = Completer();
  DownloadState? _running;

  @override
  void setNotifications(Map<String, DownloadNotifications> notifications) {}

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<String> filePath(DownloadRequest request) async =>
      '/downloads/${request.directory}/${request.fileName}';

  @override
  Future<bool> cancel(String id) async {
    cancelled.add(id);
    _held.complete(_running!.copyWith(status: DownloadStatus.canceled));
    return true;
  }

  @override
  Future<DownloadState> download(
    DownloadRequest request, {
    bool redownload = false,
    void Function(DownloadState state)? onUpdate,
  }) async {
    final running = _running = DownloadState(
      id: request.id,
      group: request.group,
      status: DownloadStatus.running,
      progress: 0.5,
    );
    onUpdate?.call(running);
    if (hold) return _held.future;
    return running.copyWith(status: result, progress: 1);
  }
}

const _request = DownloadRequest(
  id: 'ai_search_x.gz',
  url: 'https://github.test/x.gz',
  fileName: 'x.gz',
  directory: 'ai_search_downloads',
);

void main() {
  tearDown(Get.reset);

  test('returns the downloaded file and reports progress', () async {
    Get.put<DownloadService>(_FakeDownloadService(DownloadStatus.completed));
    final progress = <double>[];

    final file = await AppDownloads.downloadFile(
      _request,
      onProgress: progress.add,
    );

    expect(file.path, '/downloads/ai_search_downloads/x.gz');
    expect(progress, [0.5, 1.0]);
  });

  test('notFound becomes a badResponse DioException', () async {
    Get.put<DownloadService>(_FakeDownloadService(DownloadStatus.notFound));

    await expectLater(
      AppDownloads.downloadFile(_request),
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.badResponse,
        ),
      ),
    );
  });

  test('cancelling the token cancels the system download', () async {
    final service = _FakeDownloadService(DownloadStatus.completed, hold: true);
    Get.put<DownloadService>(service);
    final token = CancelToken();

    final future = AppDownloads.downloadFile(_request, cancelToken: token);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    token.cancel();

    await expectLater(
      future,
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.cancel,
        ),
      ),
    );
    expect(service.cancelled, ['ai_search_x.gz']);
  });

  test('an already-cancelled token throws without downloading', () async {
    final service = _FakeDownloadService(DownloadStatus.completed);
    Get.put<DownloadService>(service);

    await expectLater(
      AppDownloads.downloadFile(_request, cancelToken: CancelToken()..cancel()),
      throwsA(isA<DioException>()),
    );
  });
}
