import 'dart:io';

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'fixtures/midad/device.dart';

void main() {
  late Directory support;
  late final old = OldSearch();

  setUpAll(initMidadStorage);
  setUp(() async {
    support = await getApplicationSupportDirectory();
    for (final name in [
      'ai_search/shared/e5_small_int8.onnx',
      'ai_search/shared/tokenizer.json',
      'ai_search/hadith/metadata.json',
      'ai_search/hadith/vectors_flat.bin',
      'ai_search/history/1.json',
      'ai_search_downloads/semantic_hadith_v2_hadith_metadata.json.gz',
      'ai_search_downloads/semantic_hadith_v3_d8e5d959_hadith.sqlite.gz',
    ]) {
      File('${support.path}/$name')
        ..createSync(recursive: true)
        ..writeAsStringSync('12345');
    }
    await GetStorage().erase();
    await GetStorage().write('ai_search_shared_v2', '1');
    await GetStorage().write('ai_search_v2_hadith', '1');
  });

  bool exists(String name) => File('${support.path}/$name').existsSync();

  test('a complete section is found, a part of one is not', () async {
    expect(await old.hasSection(SearchSection.hadith), isTrue);
    expect(await old.hasSection(SearchSection.fiqh), isFalse);
    expect(await old.bytes(), 20);
    File('${support.path}/ai_search/hadith/vectors_flat.bin').deleteSync();
    expect(await old.hasSection(SearchSection.hadith), isFalse);
  });

  test('deleting the old version keeps the chat history', () async {
    await old.deleteSection(SearchSection.hadith);
    expect(await old.hasSection(SearchSection.hadith), isFalse);
    expect(exists('ai_search/shared/tokenizer.json'), isTrue);
    await old.deleteModel();
    expect(await old.bytes(), 0);
    expect(exists('ai_search/history/1.json'), isTrue);
  });

  test('deleting it removes its unfinished downloads only', () async {
    await old.deleteModel();
    final [left] = Directory('${support.path}/ai_search_downloads').listSync();
    expect(left.path, endsWith('hadith.sqlite.gz'));
  });
}
