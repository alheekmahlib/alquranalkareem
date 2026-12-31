part of '../ai_search.dart';

/// البحث في ملف قسم واحد من الصيغة 3 (`tools/midad_index/section.py`).
///
/// لا يحتفظ بشيء في الذاكرة: يُفتح الملف للقراءة ويُمسح ويُغلق في معزل، فلا
/// تتجمد الواجهة. النتائج مطابقة لنسخة بايثون التي قيست بها الجودة.
abstract final class SectionSearch {
  static const format = 3;
  static const dimension = 256;

  /// أدنى قرب لأقرب نص في القسم. دونه السؤال خارج موضوعه، فلا يُعرض منه شيء.
  /// قيس بـ `measure.py` على كامل النصوص.
  static const relevanceFloor = 0.522;

  static const _candidates = 50;
  static const _rankConstant = 10;
  static const _meaningWeight = 2;

  /// أقرب النصوص إلى السؤال، الأفضل أولًا.
  ///
  /// [vector] من [QueryEncoder]. يرمي [FileSystemException] إن لم يوجد الملف،
  /// و[FormatException] إن كان تالفًا أو من صيغة أخرى.
  static Future<List<SearchResult>> search({
    required String path,
    required String sectionId,
    required String question,
    required Float32List vector,
    int limit = 15,
    double floor = relevanceFloor,
  }) async {
    if (vector.length != dimension) {
      throw ArgumentError.value(vector.length, 'vector', 'expected $dimension');
    }
    return Isolate.run(
      () => _search(path, sectionId, question, vector, limit, floor),
    );
  }

  static Future<List<SearchResult>> _search(
    String path,
    String sectionId,
    String question,
    Float32List vector,
    int limit,
    double floor,
  ) async {
    // دون هذا ينشئ SQLite ملفًا فارغًا.
    if (!File(path).existsSync()) {
      throw FileSystemException('Search section not found', path);
    }
    final file = _SectionFile(path);
    try {
      final near = _nearness(await file.vectors(), vector);
      final meaning = _nearest(near);
      if (meaning.isEmpty || near[meaning.first - 1] < floor) return [];
      final ranked = _fuse(meaning, await file.words(question)).take(limit);
      return await file.passages(sectionId, {
        for (final id in ranked) id: near[id - 1],
      });
    } on SqliteException catch (e) {
      throw FormatException('Damaged search section: ${e.message}', path);
    } finally {
      await file.close();
    }
  }

  /// جيب التمام بين السؤال وكل قطعة. القطعة رقم `id` في الموضع `id - 1`.
  static Float64List _nearness(Int8List vectors, Float32List query) {
    final near = Float64List(vectors.length ~/ dimension);
    for (var row = 0, at = 0; row < near.length; row++, at += dimension) {
      var dot = 0.0;
      var square = 0;
      for (var k = 0; k < dimension; k++) {
        final value = vectors[at + k];
        dot += value * query[k];
        square += value * value;
      }
      near[row] = square == 0 ? 0 : dot / sqrt(square);
    }
    return near;
  }

  /// أرقام أقرب القطع، والأسبق في الكتاب أولًا عند التساوي.
  static List<int> _nearest(Float64List near) {
    final best = <int>[];
    for (var row = 0; row < near.length; row++) {
      final isFull = best.length == _candidates;
      if (isFull && near[row] <= near[best.last - 1]) continue;
      var at = best.length;
      while (at > 0 && near[best[at - 1] - 1] < near[row]) {
        at--;
      }
      best.insert(at, row + 1);
      if (isFull) best.removeLast();
    }
    return best;
  }

  /// دمج الترتيبين بالرتب، والمعنى مقدَّم.
  static List<int> _fuse(List<int> meaning, List<int> words) {
    final scores = <int, double>{};
    void add(List<int> ranked, int weight) {
      for (final (i, id) in ranked.indexed) {
        scores[id] = (scores[id] ?? 0) + weight / (_rankConstant + i + 1);
      }
    }

    add(meaning, _meaningWeight);
    add(words, 1);
    final order = {for (final (i, id) in scores.keys.indexed) id: i};
    // sort لا يحفظ ترتيب المتساوي.
    return scores.keys.toList()..sort((a, b) {
      final byScore = scores[b]!.compareTo(scores[a]!);
      return byScore != 0 ? byScore : order[a]!.compareTo(order[b]!);
    });
  }
}

/// ملف القسم مفتوحًا للقراءة. جداوله يبنيها السكربت لا التطبيق.
class _SectionFile extends GeneratedDatabase {
  _SectionFile(String path)
    : super(
        NativeDatabase(
          File(path),
          setup: (db) => db.execute('PRAGMA query_only = 1'),
          enableMigrations: false,
        ),
      );

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo<drift.Table, Object?>> get allTables => const [];

  /// متجهات القسم متتابعة، بعد التحقق من صيغته واكتماله.
  Future<Int8List> vectors() async {
    final meta = {
      for (final row in await customSelect(
        "SELECT key, value FROM meta WHERE key IN ('format', 'dim', 'count')",
      ).get())
        row.read<String>('key'): row.read<int>('value'),
    };
    final count = meta['count'] ?? 0;
    final vectors = Int8List(count * SectionSearch.dimension);
    var at = 0;
    if (meta['format'] == SectionSearch.format &&
        meta['dim'] == SectionSearch.dimension) {
      for (final row in await customSelect(
        'SELECT v FROM vectors ORDER BY first',
      ).get()) {
        final block = row.read<Uint8List>('v');
        if (at + block.length > vectors.length) break;
        vectors.setAll(at, Int8List.sublistView(block));
        at += block.length;
      }
    }
    if (at == 0 || at != vectors.length) {
      throw FormatException('Not a complete search section: $meta');
    }
    return vectors;
  }

  /// أرقام القطع التي فيها كلمات السؤال، الأقرب أولًا.
  Future<List<int>> words(String question) async {
    final forms = ArabicStemmer.queryTerms(
      question,
    ).expand(ArabicStemmer.expand);
    if (forms.isEmpty) return const [];
    final rows = await customSelect(
      'SELECT rowid AS id FROM passages_fts WHERE passages_fts MATCH ? '
      'ORDER BY bm25(passages_fts, 2.0, 1.0), rowid LIMIT ?',
      variables: [
        Variable.withString(forms.map((form) => '"$form"').join(' OR ')),
        Variable.withInt(SectionSearch._candidates),
      ],
    ).get();
    return [for (final row in rows) row.read<int>('id')];
  }

  /// نصوص [near] (الرقم ← القرب) بترتيبها.
  Future<List<SearchResult>> passages(
    String sectionId,
    Map<int, double> near,
  ) async {
    final rows = await customSelect(
      'SELECT p.id, p.body, p.matn, p.reference, b.name AS book, b.author, '
      'c.title, o.name AS origin FROM passages p '
      'JOIN books b ON b.id = p.book_id '
      'LEFT JOIN chapters c ON c.id = p.chapter_id '
      'LEFT JOIN origins o ON o.id = p.origin_id '
      'WHERE p.id IN (${near.keys.join(',')})',
    ).get();
    final found = {
      for (final row in rows)
        row.read<int>('id'): SearchMetadata(
          id: row.read<int>('id'),
          preview: row.read<String>('body'),
          source: row.read<String>('book'),
          author: row.read<String>('author'),
          type: sectionId,
          reference: row.read<String>('reference'),
          details: {
            'title': ?row.readNullable<String>('title'),
            'origin': ?row.readNullable<String>('origin'),
            'matn': row.read<int>('matn'),
            'page_number': ?int.tryParse(row.read<String>('reference')),
          },
        ),
    };
    return [
      for (final MapEntry(key: id, value: score) in near.entries)
        SearchResult(score: score, metadata: found[id]!, sectionId: sectionId),
    ];
  }
}
