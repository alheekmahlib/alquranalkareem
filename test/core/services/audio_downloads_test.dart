import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:alquranalkareem/core/services/app_downloads.dart';
import 'package:alquranalkareem/core/services/audio_downloads.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:network_kit/network_kit.dart' hide CancelToken, DioException;

/// خدمة نظام وهمية: كل تحميل يبقى جاريًا حتى [finish] أو الإلغاء.
class _FakeDownloadService extends DownloadService {
  final _updates = StreamController<DownloadState>.broadcast();
  final List<DownloadRequest> enqueued = [];
  final List<String> cancelled = [];
  final Set<String> active = {};
  final Set<String> saved = {};

  void finish(String id, [DownloadStatus status = DownloadStatus.completed]) {
    active.remove(id);
    if (status == DownloadStatus.completed) saved.add(id);
    _updates.add(DownloadState(id: id, group: '', status: status));
  }

  @override
  Stream<DownloadState> get updates => _updates.stream;

  @override
  void setNotifications(Map<String, DownloadNotifications> notifications) {}

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<String> filePath(DownloadRequest request) async =>
      '/documents/${request.directory}/${request.fileName}';

  @override
  Future<bool> isDownloaded(DownloadRequest request) async =>
      saved.contains(request.id);

  @override
  Future<bool> enqueue(
    DownloadRequest request, {
    bool redownload = false,
  }) async {
    if (active.contains(request.id) || saved.contains(request.id)) return true;
    active.add(request.id);
    enqueued.add(request);
    return true;
  }

  @override
  Future<bool> cancel(String id) async {
    if (active.contains(id)) {
      cancelled.add(id);
      finish(id, DownloadStatus.canceled);
    }
    return true;
  }

  @override
  Future<DownloadState> download(
    DownloadRequest request, {
    bool redownload = false,
    void Function(DownloadState state)? onUpdate,
  }) async {
    final result = updates.firstWhere((state) => state.id == request.id);
    await enqueue(request);
    return saved.contains(request.id)
        ? DownloadState(
            id: request.id,
            group: '',
            status: DownloadStatus.completed,
          )
        : result;
  }
}

/// خادم وهمي: كل طلب ينتظر حتى يُجاب.
class _FakeServer implements HttpClientAdapter {
  final Map<String, Completer<int>> open = {};
  final List<String> requested = [];

  void answer(String url, [int status = 200]) =>
      open.remove(url)!.complete(status);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final url = '${options.uri}';
    requested.add(url);
    final reply = open[url] = Completer();
    cancelFuture?.then((_) => open.remove(url));
    return ResponseBody.fromBytes([1, 2, 3], await reply.future);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final ayahs = <AyahFile>[
    for (var i = 1; i <= 20; i++)
      (
        url: 'https://everyayah.com/data/Husary/${2000 + i}00.mp3',
        path: 'Husary/${2000 + i}00.mp3',
        ayahUQNumber: 7 + i,
      ),
  ];
  final urls = [for (final ayah in ayahs) ayah.url];
  late _FakeDownloadService service;
  late _FakeServer server;
  late Directory folder;
  late List<int> savedAyahs;
  late AudioDownloads downloads;
  late CancelToken token;

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 40));
  void lifecycle(AppLifecycleState state) =>
      binding.handleAppLifecycleStateChanged(state);
  File fileOf(int i) => File('${folder.path}/${ayahs[i].path}');

  setUp(() {
    service = _FakeDownloadService();
    Get.put<DownloadService>(service);
    server = _FakeServer();
    folder = Directory.systemTemp.createTempSync('audio_downloads');
    savedAyahs = [];
    token = CancelToken();
    downloads = AudioDownloads(
      missingAyahs: () async => [
        for (final (i, ayah) in ayahs.indexed)
          if (!fileOf(i).existsSync()) ayah,
      ],
      onAyahSaved: (ayah) => savedAyahs.add(ayah.ayahUQNumber),
      surahInfo: (url) => (path: 'reader/002.mp3', name: 'البقرة'),
      documents: () async => folder,
      dio: Dio()..httpClientAdapter = server,
    );
  });
  tearDown(() async {
    // حتى لا تبقى دفعة جارية إلى الاختبار التالي.
    token.cancel();
    await settle();
    Get.reset();
    folder.deleteSync(recursive: true);
  });

  test('السورة تُميَّز عن الآية من الرابط', () {
    expect(AudioDownloads.isSurahUrl('https://x.test/quran/a/002.mp3'), isTrue);
    expect(
      AudioDownloads.isSurahUrl('https://everyayah.com/data/a/112001.mp3'),
      isFalse,
    );
    // الآية رقم 112 في المصحف، لا السورة 112.
    expect(
      AudioDownloads.isSurahUrl(
        'https://cdn.islamic.network/quran/audio/128/ar.ahmedajamy/112.mp3',
      ),
      isFalse,
    );
  });

  test('السورة تُنزّل إلى مسارها في المكتبة مع إشعار', () async {
    final path = downloads.download('https://x.test/quran/a/002.mp3');
    await settle();
    final request = service.enqueued.single;
    service.finish(request.id);

    expect(await path, '/documents/reader/002.mp3');
    expect(request.location, DownloadLocation.applicationDocuments);
    expect(request.displayName, 'البقرة');
    expect(DownloadGroups.all, contains(request.group));
  });

  test(
    'آيات الدفعة تُنزّل ثمانيًا معًا، وكلما اكتملت واحدة بدأت أخرى',
    () async {
      final first = downloads.download(urls.first, cancelToken: token);
      await settle();
      expect(server.requested, unorderedEquals(urls.take(8)));

      server.answer(urls[3]);
      await settle();
      expect(server.requested, unorderedEquals(urls.take(9)));
      expect(savedAyahs, [ayahs[3].ayahUQNumber]);
      expect(fileOf(3).existsSync(), isTrue);

      server.answer(urls.first);
      expect(await first, fileOf(0).path);
      expect(service.enqueued, isEmpty);
    },
  );

  test('طلب آية اكتملت من قبل لا ينزّلها ثانية', () async {
    downloads.download(urls.first, cancelToken: token).ignore();
    await settle();
    server.answer(urls[1]);
    await downloads.download(urls[1]);

    expect(server.requested.where((url) => url == urls[1]), hasLength(1));
  });

  test('بعد فشل آية تتوقف البقية، وطلب التالية يستأنفها', () async {
    final first = downloads.download(urls.first, cancelToken: token);
    await settle();
    final expectation = expectLater(first, throwsA(isA<DioException>()));
    server.answer(urls.first, 500);
    await expectation;
    await settle();
    expect(server.requested, hasLength(8));

    // البقية ما زالت تُنزَّل حين تطلب المكتبة ما بعدها.
    downloads.download(urls[8], cancelToken: token).ignore();
    await settle();
    expect(server.open.keys, unorderedEquals(urls.take(8)));
  });

  test('النظام يستلم الباقي عند الخروج، ويعود إلى Dio عند الرجوع', () async {
    final first = downloads.download(urls.first, cancelToken: token);
    await settle();
    server.answer(urls[1]);
    await settle();

    lifecycle(AppLifecycleState.inactive);
    await settle();
    expect(server.open, isEmpty);
    expect(
      service.enqueued.map((r) => r.url),
      unorderedEquals([urls.first, ...urls.skip(2)]),
    );
    // بلا إشعار لكل آية.
    expect(DownloadGroups.all, isNot(contains(service.enqueued.first.group)));
    fileOf(0).writeAsBytesSync([1]);
    service.finish(service.enqueued.first.id);
    expect(await first, fileOf(0).path);

    lifecycle(AppLifecycleState.resumed);
    await settle();
    expect(service.active, isEmpty);
    expect(server.open.keys, unorderedEquals(urls.sublist(2, 10)));
  });

  test('الإلغاء يوقف الدفعة كلها ويُبقي ما اكتمل', () async {
    final future = downloads.download(urls.first, cancelToken: token);
    await settle();
    server.answer(urls[2]);
    await settle();
    final expectation = expectLater(future, throwsA(isA<DioException>()));
    token.cancel();
    await expectation;
    await settle();

    expect(server.open, isEmpty);
    expect(server.requested, hasLength(9));
    expect(fileOf(2).existsSync(), isTrue);
  });

  test('الإلغاء بين آيتين يوقف بقية الدفعة أيضًا', () async {
    final future = downloads.download(urls.first, cancelToken: token);
    await settle();
    server.answer(urls.first);
    await future;
    token.cancel();
    await settle();

    expect(server.open, isEmpty);
  });
}
