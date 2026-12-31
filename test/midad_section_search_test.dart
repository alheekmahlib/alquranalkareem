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
    String sectionId = 'hadith',
  }) => SectionSearch.search(
    path: path,
    sectionId: sectionId,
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

  test('a book text comes with what is around it in its chapter', () async {
    final found = {
      for (final expected in searches)
        for (final result in await search(expected, sectionId: 'fiqh'))
          result.metadata.id: result.metadata,
    };
    var inside = 0, across = 0;
    for (final text in found.values) {
      final next = found[text.id + 1];
      if (next == null) continue;
      final isSame =
          next.source == text.source &&
          next.details['title'] == text.details['title'];
      expect(text.after, isSame ? next.preview : null);
      expect(next.before, isSame ? text.preview : null);
      isSame ? inside++ : across++;
    }
    expect(inside, greaterThan(0));
    expect(across, greaterThan(0));
  });

  test('a hadith stands alone', () async {
    for (final expected in searches) {
      for (final found in await search(expected)) {
        expect(found.metadata.before, isNull);
        expect(found.metadata.after, isNull);
      }
    }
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

  // الحالات نفسها في tools/midad_index/tests/test_section.py.
  group('texts of tafsir are ranked by their ayah', () {
    test('an ayah found in several tafsirs rises', () {
      expect(
        SectionSearch.agree(
          {3: .18, 1: .17, 2: .16},
          {3: ('7:77', 6), 1: ('27:18', 2), 2: ('27:17-19', 3)},
        ),
        [1, 3, 2],
      );
    });

    test('two texts of one tafsir do not support each other', () {
      expect(
        SectionSearch.agree(
          {3: .18, 1: .17, 2: .16},
          {3: ('7:77', 6), 1: ('27:18', 2), 2: ('27:18', 2)},
        ),
        [3, 1, 2],
      );
    });

    test('the first texts are about different ayahs and none is lost', () {
      final places = {
        for (var i = 1; i <= 4; i++) i: ('2:255', i),
        for (var i = 5; i <= 10; i++) i: ('3:$i', 1),
      };
      expect(
        SectionSearch.agree({for (final i in places.keys) i: 1 / i}, places),
        [1, 5, 6, 7, 8, 2, 3, 4, 9, 10],
      );
    });
  });
}
