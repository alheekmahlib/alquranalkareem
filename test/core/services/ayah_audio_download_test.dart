import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alquranalkareem/core/services/ayah_audio_share_service.dart';

void main() {
  final surah = List<int>.generate(100, (i) => i);
  late HttpServer server;
  late Directory folder;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('ayah_audio');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final range = RegExp(
        r'bytes=(\d+)-(\d+)',
      ).firstMatch(request.headers.value('range') ?? '');
      final response = request.response;
      if (range == null) {
        response.add(surah);
      } else {
        final start = int.parse(range[1]!);
        final end = int.parse(range[2]!);
        response
          ..statusCode = HttpStatus.partialContent
          ..headers.set('content-range', 'bytes $start-$end/${surah.length}')
          ..add(surah.sublist(start, end + 1));
      }
      await response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await folder.delete(recursive: true);
  });

  String url([String piece = '']) =>
      'http://127.0.0.1:${server.port}/002.mp3$piece';

  test('ملف آية كامل يُنزّل كما هو وينشأ مجلده', () async {
    final path = '${folder.path}/reader/002005.mp3';
    await downloadAyahAudio(Dio(), url(), path);
    expect(File(path).readAsBytesSync(), surah);
  });

  test('آية داخل ملف سورة: يُنزّل مقطعها وحده', () async {
    final path = '${folder.path}/002005.mp3';
    await downloadAyahAudio(Dio(), url('#bytes=10-20/100'), path);
    expect(File(path).readAsBytesSync(), surah.sublist(10, 20));
  });

  test('ملف تغيّر حجمه على الخادم: خطأ بلا ملف', () async {
    final path = '${folder.path}/002005.mp3';
    await expectLater(
      downloadAyahAudio(Dio(), url('#bytes=10-20/90'), path),
      throwsFormatException,
    );
    expect(File(path).existsSync(), isFalse);
  });
}
