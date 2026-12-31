part of '../ai_search.dart';

/// إصدار بيانات القسم الذي يُبحث فيه على هذا الجهاز.
enum SectionVersion { none, old, current }

/// تعذّر تشغيل نموذج البحث، فلا يُبحث في أي قسم.
class SearchModelException implements Exception {
  const SearchModelException(this.cause);

  final Object cause;

  @override
  String toString() => 'SearchModelException: $cause';
}

/// سؤال يُبحث عنه في قسم أو أكثر، ويحوّله كل نموذج مرة واحدة.
class DeviceQuestion {
  DeviceQuestion(this.text);

  final String text;
  Future<Float32List>? _vector;
  Future<List<double>>? _oldVector;
}

/// البحث على الجهاز وملفاته: تنزيلها وحذفها والترقية من الإصدار السابق.
///
/// ما دام القسم محمّلًا بإصداره السابق فالبحث فيه، ولا يُحذف إلا بعد أن يعمل
/// الجديد على هذا الجهاز. فلا يفقد المستخدم بحثًا كان يعمل.
class DeviceSearch {
  DeviceSearch({
    SearchFileStore? store,
    OldSearch? old,
    QueryEncoder Function(String directory)? encoder,
    this.modelFiles = const [SearchFiles.model, SearchFiles.tokenizer],
  }) : _store = store ?? SearchFileStore(),
       _old = old ?? OldSearch(),
       _newEncoder = encoder ?? QueryEncoder.new;

  static int get modelDownloadBytes =>
      SearchFiles.model.downloadBytes + SearchFiles.tokenizer.downloadBytes;

  final SearchFileStore _store;
  final OldSearch _old;
  final QueryEncoder Function(String directory) _newEncoder;
  final List<SearchFile> modelFiles;

  QueryEncoder? _encoder;
  Future<void> _last = Future.value();

  Future<bool> hasModel() async {
    for (final file in modelFiles) {
      if (!await _store.isInstalled(file)) return false;
    }
    return true;
  }

  Future<SectionVersion> versionOf(SearchSection section) async {
    if (await _old.hasSection(section)) return SectionVersion.old;
    final file = section.file;
    return file != null && await _store.isInstalled(file) && await hasModel()
        ? SectionVersion.current
        : SectionVersion.none;
  }

  /// ما تشغله ملفات الإصدار السابق على الجهاز.
  Future<int> oldBytes() => _old.bytes();

  /// ينزّل النموذج ويجرّبه. يرمي ما يرميه [SearchFileStore.install]، أو
  /// [SearchModelException] إن لم يعمل على هذا الجهاز.
  Future<void> downloadModel({
    void Function(double progress)? onProgress,
    void Function()? onCheck,
    CancelToken? cancelToken,
  }) async {
    final total = modelFiles.fold(0, (sum, file) => sum + file.downloadBytes);
    var done = 0;
    for (final file in modelFiles) {
      await _store.install(
        file,
        onProgress: (p) =>
            onProgress?.call((done + p * file.downloadBytes) / total),
        onCheck: file == modelFiles.last ? onCheck : null,
        cancelToken: cancelToken,
      );
      done += file.downloadBytes;
    }
    try {
      await _probe();
    } on SearchModelException {
      await deleteModel();
      rethrow;
    }
  }

  /// ينزّل القسم ويجرّب البحث فيه، ثم يحذف إصداره السابق إن وُجد.
  Future<void> downloadSection(
    SearchSection section, {
    void Function(double progress)? onProgress,
    void Function()? onCheck,
    CancelToken? cancelToken,
  }) async {
    final file = section.file!;
    await _store.install(
      file,
      onProgress: onProgress,
      onCheck: onCheck,
      cancelToken: cancelToken,
    );
    final vector = await _probe();
    try {
      final found = await _searchFile(section, _probeText, vector, 1, floor: 0);
      if (found.isEmpty) throw FormatException('Empty section', section.id);
    } on FormatException {
      await _store.delete(file);
      rethrow;
    }
    await _alone(() => _deleteOld(section));
  }

  Future<void> deleteSection(SearchSection section) => _alone(() async {
    final file = section.file;
    if (file != null) await _store.delete(file);
    await _deleteOld(section);
  });

  Future<void> deleteModel() => _alone(() async {
    await _encoder?.close();
    _encoder = null;
    for (final file in modelFiles) {
      await _store.delete(file);
    }
  });

  /// أقرب نصوص [section] إلى السؤال. قد تكون فارغة إن كان خارج موضوعه.
  ///
  /// يرمي [SearchModelException] إن تعذّر النموذج، وغيره إن تعذّر القسم وحده.
  Future<List<SearchResult>> search(
    SearchSection section,
    DeviceQuestion question, {
    int limit = 15,
  }) => _alone(() async {
    if (await versionOf(section) == SectionVersion.old) {
      final vector = await _guard(
        () => question._oldVector ??= _old.encode(question.text),
      );
      return _old.search(section, question.text, vector, limit: limit);
    }
    final vector = await _guard(
      () => question._vector ??= _encode(question.text),
    );
    return _searchFile(section, question.text, vector, limit);
  });

  static const _probeText = 'فضل الصلاة';

  Future<Float32List> _probe() => _guard(() => _encode(_probeText));

  Future<Float32List> _encode(String text) async =>
      (_encoder ??= _newEncoder(await _store.directory)).encode(text);

  Future<List<SearchResult>> _searchFile(
    SearchSection section,
    String text,
    Float32List vector,
    int limit, {
    double floor = SectionSearch.relevanceFloor,
  }) async => SectionSearch.search(
    path: await _store.pathOf(section.file!),
    sectionId: section.id,
    question: text,
    vector: vector,
    limit: limit,
    floor: floor,
  );

  /// يحذف الإصدار السابق من القسم، ونموذجه مع آخر قسم.
  Future<void> _deleteOld(SearchSection section) async {
    await _old.deleteSection(section);
    for (final other in SearchSection.all) {
      if (await _old.hasSection(other)) return;
    }
    await _old.deleteModel();
  }

  static Future<T> _guard<T>(Future<T> Function() encode) async {
    try {
      return await encode();
    } catch (e, stack) {
      Error.throwWithStackTrace(SearchModelException(e), stack);
    }
  }

  /// بحث أو حذف واحد في كل مرة: لا يُحذف ملف والبحث فيه جارٍ، ولا يجتمع
  /// قسمان من الإصدار السابق في الذاكرة.
  Future<T> _alone<T>(Future<T> Function() action) {
    final result = _last.then((_) => action());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }
}
