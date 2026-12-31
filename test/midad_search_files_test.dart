import 'dart:convert';
import 'dart:io';

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final content = utf8.encode('نص الملف ' * 5000);
  final file = SearchFile(
    name: 'hadith.sqlite',
    tag: 'semantic_hadith_v3',
    bytes: content.length,
    downloadBytes: gzip.encode(content).length,
    sha256: sha256.convert(content).toString(),
  );
  late Directory folder;
  late List<int> served;
  late int fetches;

  File staged() => File('${folder.path}/staged.gz');
  File installed() => File('${folder.path}/files/hadith.sqlite');

  Future<File> fetch(
    SearchFile file, {
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    fetches++;
    onProgress?.call(1);
    return staged()..writeAsBytesSync(served);
  }

  late SearchFileStore store;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('midad');
    served = gzip.encode(content);
    fetches = 0;
    store = SearchFileStore(directory: '${folder.path}/files', fetch: fetch);
  });
  tearDown(() => folder.deleteSync(recursive: true));

  List<String> leftovers() => [
    for (final entity in folder.listSync(recursive: true))
      if (entity is File) entity.uri.pathSegments.last,
  ];

  test('a downloaded file is unpacked and only it stays', () async {
    final progress = <double>[];
    var checked = false;
    await store.install(
      file,
      onProgress: progress.add,
      onCheck: () => checked = true,
    );
    expect(installed().readAsBytesSync(), content);
    expect(await store.isInstalled(file), isTrue);
    expect(leftovers(), ['hadith.sqlite']);
    expect((progress.last, checked), (1, true));
  });

  test('an installed file is not downloaded again', () async {
    await store.install(file);
    await store.install(file);
    expect(fetches, 1);
  });

  test('another file under the same name is refused', () async {
    served = gzip.encode(utf8.encode('ملف آخر'));
    await expectLater(store.install(file), throwsFormatException);
    expect(await store.isInstalled(file), isFalse);
    expect(leftovers(), isEmpty, reason: 'the bad copy must not be reused');
  });

  test('a cut download is refused', () async {
    served = served.sublist(0, served.length ~/ 2);
    await expectLater(store.install(file), throwsFormatException);
    expect(leftovers(), isEmpty);
  });

  test('a file that cannot be written keeps the download for later', () async {
    final blocked = Directory('${installed().path}.part')
      ..createSync(recursive: true);
    await expectLater(store.install(file), throwsA(isA<FileSystemException>()));
    expect(await store.isInstalled(file), isFalse);
    expect(leftovers(), ['staged.gz']);
    blocked.deleteSync();
    await store.install(file);
    expect(await store.isInstalled(file), isTrue);
  });

  test('cancelling leaves nothing installed', () async {
    final token = CancelToken()..cancel();
    await expectLater(
      store.install(file, cancelToken: token),
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.cancel,
        ),
      ),
    );
    expect(await store.isInstalled(file), isFalse);
  });

  test('a deleted file is gone', () async {
    await store.install(file);
    await store.delete(file);
    await store.delete(file);
    expect(await store.isInstalled(file), isFalse);
  });

  test('every released file has a full checksum and its own release', () {
    final files = [
      SearchFiles.model,
      SearchFiles.tokenizer,
      ...SearchFiles.sections.values,
    ];
    for (final file in files) {
      expect(file.sha256, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(file.downloadBytes, lessThan(file.bytes));
      expect(file.tag, endsWith('_v3'));
    }
    expect(files.map((file) => file.name).toSet(), hasLength(files.length));
  });
}
