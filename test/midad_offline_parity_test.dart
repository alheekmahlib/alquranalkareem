import 'dart:convert';
import 'dart:io';

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/midad/support.dart';

/// كل أسئلة القياس على الأقسام الكاملة (300 م.ب، خارج git). تُولَّد بـ:
/// `python fixture.py --full .work/parity`
void main() {
  const work = 'tools/midad_index/.work';
  final file = File('$work/parity/searches.json');

  test(
    'the full sections give the measured results',
    timeout: const Timeout(Duration(minutes: 5)),
    skip: file.existsSync() ? false : 'the sections are not built here',
    () async {
      final searches = (jsonDecode(file.readAsStringSync()) as List)
          .cast<Map<String, dynamic>>();
      final different = <String>[];
      final times = <String, List<int>>{};
      for (final search in searches) {
        final section = search['section'] as String;
        final watch = Stopwatch()..start();
        final found = await SectionSearch.search(
          path: '$work/out/$section.sqlite',
          sectionId: section,
          question: search['question'] as String,
          vector: midadVector(search),
          floor: 0,
        );
        times.putIfAbsent(section, () => []).add(watch.elapsedMilliseconds);
        final ids = [for (final result in found) result.metadata.id];
        if (ids.join(',') != (search['ids'] as List).join(',')) {
          different.add('${search['question']}: $ids / ${search['ids']}');
        }
      }
      for (final MapEntry(key: section, value: all) in times.entries) {
        all.sort();
        // ignore: avoid_print
        print('$section: median ${all[all.length ~/ 2]} ms, max ${all.last}');
      }
      expect(different, isEmpty);
    },
  );
}
