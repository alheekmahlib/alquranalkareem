import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/midad/support.dart';

/// قسم صغير بناه `tools/midad_index/fixture.py`، ومعه نتائج نسخة بايثون التي
/// قيست بها الجودة.
const _path = 'test/fixtures/midad/section.sqlite';

void main() {
  final expected =
      jsonDecode(File('test/fixtures/midad/section.json').readAsStringSync())
          as Map<String, dynamic>;
  final searches = (expected['searches'] as List).cast<Map<String, dynamic>>();

  Future<List<SearchResult>> search(
    Map<String, dynamic> search, {
    String? question,
    Float32List? vector,
    String path = _path,
    double floor = 0,
  }) => SectionSearch.search(
    path: path,
    sectionId: 'hadith',
    question: question ?? search['question'] as String,
    vector: vector ?? midadVector(search),
    floor: floor,
  );

  test('gives the measured results in the same order', () async {
    for (final expected in searches) {
      final found = await search(expected);
      final reason = expected['question'] as String;
      expect(found.map((r) => r.metadata.id), expected['ids'], reason: reason);
      for (final (i, score) in (expected['scores'] as List).indexed) {
        expect(found[i].score, closeTo(score as num, 1e-4), reason: reason);
      }
    }
  });

  test('a passage comes with its text, book and required credit', () async {
    final passage = expected['passage'] as Map<String, dynamic>;
    final all = [for (final s in searches) ...await search(s)];
    final found = all.firstWhere((r) => r.metadata.id == passage['id']);
    expect(found.sectionId, 'hadith');
    expect(found.metadata.preview, passage['body']);
    expect(found.metadata.source, passage['book']);
    expect(found.metadata.author, passage['author']);
    expect(found.metadata.details['origin'], passage['origin']);
    expect(found.metadata.details['title'], passage['title']);
  });

  test('a question of no words is searched by meaning alone', () async {
    expect(await search(searches.first, question: '؟؟'), isNotEmpty);
  });

  test('nothing is shown when the nearest passage is far', () async {
    expect(await search(searches.first, floor: 0.99), isEmpty);
  });

  test('a vector of another model is refused', () {
    expect(
      search(searches.first, vector: Float32List(384)),
      throwsArgumentError,
    );
  });

  test('a damaged or missing file fails and is left as it is', () async {
    final folder = Directory.systemTemp.createTempSync('midad');
    addTearDown(() => folder.deleteSync(recursive: true));
    final damaged = File('${folder.path}/damaged.sqlite')
      ..writeAsStringSync('not a database' * 100);
    await expectLater(
      search(searches.first, path: damaged.path),
      throwsFormatException,
    );
    expect(damaged.readAsStringSync(), startsWith('not a database'));

    final missing = '${folder.path}/missing.sqlite';
    await expectLater(
      search(searches.first, path: missing),
      throwsA(isA<FileSystemException>()),
    );
    expect(File(missing).existsSync(), isFalse);
  });

  test('searching does not change the file', () async {
    final before = File(_path).readAsBytesSync();
    await search(searches.first);
    expect(File(_path).readAsBytesSync(), before);
  });
}
