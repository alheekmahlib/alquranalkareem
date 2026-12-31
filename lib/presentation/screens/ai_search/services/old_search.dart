part of '../ai_search.dart';

/// بحث الإصدار السابق (v2) لمن نزّله ولم يرقَّ بعد: بحث وحذف بلا تنزيل.
///
/// يُحذف مع [EmbeddingService] و[VectorSearchService] و[BM25Service] حين لا
/// يبقى من يستعمله.
class OldSearch {
  final _vectors = VectorSearchService();
  final _words = BM25Service();
  final _model = EmbeddingService();
  final _box = GetStorage();

  static const _modelKey = 'ai_search_shared_v2';
  static const _modelFolder = 'shared';

  static String _sectionKey(SearchSection section) =>
      'ai_search_v2_${section.id}';

  /// في المجلد نفسه سجل محادثات المستخدم، فلا يُحذف كاملًا.
  static Future<Directory> _folder(String name) async => Directory(
    '${(await getApplicationSupportDirectory()).path}/ai_search/$name',
  );

  static Future<bool> _has(String folder, List<String> names) async {
    final path = (await _folder(folder)).path;
    for (final name in names) {
      if (!await File('$path/$name').exists()) return false;
    }
    return true;
  }

  /// هل القسم محمّل كاملًا ومعه نموذجه؟
  Future<bool> hasSection(SearchSection section) async =>
      _box.read<String>(_modelKey) == '1' &&
      _box.read<String>(_sectionKey(section)) != null &&
      await _has(_modelFolder, ['e5_small_int8.onnx', 'tokenizer.json']) &&
      await _has(section.id, ['metadata.json', 'vectors_flat.bin']);

  Future<List<double>> encode(String question) async {
    // init لا يرمي إن رفض الجهاز النموذج، بل يرمي embed.
    await _model.init();
    return _model.embed(question);
  }

  /// يحمّل القسم في الذاكرة ثم يفرّغه، فلا يجتمع قسمان.
  Future<List<SearchResult>> search(
    SearchSection section,
    String question,
    List<double> vector, {
    required int limit,
  }) async {
    final id = section.id;
    try {
      await _vectors.loadSection(id);
      // فهرس الكلمات للأقسام الصغيرة وحدها.
      const wordsThreshold = 10000;
      if (_vectors.sectionChunkCount(id) <= wordsThreshold) {
        try {
          await _words.loadSection(id);
        } catch (e) {
          log('BM25 load failed for $id: $e', name: 'AiSearch');
        }
      }
      if (_words.sectionDocCount(id) == 0) {
        return await _vectors.searchSection(id, vector, topK: limit);
      }
      return await _vectors.hybridSearchSection(
        id,
        vector,
        _words.normalize(_words.score(id, question)),
        topK: limit,
      );
    } finally {
      _vectors.unloadSection(id);
      _words.unloadSection(id);
    }
  }

  Future<void> deleteSection(SearchSection section) async {
    await _delete(section.id);
    await _box.remove(_sectionKey(section));
  }

  Future<void> deleteModel() async {
    await _model.close();
    await _delete(_modelFolder);
    await _box.remove(_modelKey);
    await _deleteDownloads();
  }

  /// ما تشغله ملفات هذا الإصدار على الجهاز.
  Future<int> bytes() async {
    var total = 0;
    for (final name in [
      _modelFolder,
      for (final s in SearchSection.all) s.id,
    ]) {
      final folder = await _folder(name);
      if (!await folder.exists()) continue;
      await for (final entity in folder.list(recursive: true)) {
        if (entity is File) total += await entity.length();
      }
    }
    return total;
  }

  /// تنزيلات هذا الإصدار التي لم تُفك.
  static Future<void> _deleteDownloads() async {
    final support = await getApplicationSupportDirectory();
    final folder = Directory('${support.path}/ai_search_downloads');
    if (!await folder.exists()) return;
    await for (final entity in folder.list()) {
      if (entity is File && entity.uri.pathSegments.last.contains('_v2_')) {
        await entity.delete();
      }
    }
  }

  static Future<void> _delete(String name) async {
    final folder = await _folder(name);
    if (await folder.exists()) await folder.delete(recursive: true);
  }
}
