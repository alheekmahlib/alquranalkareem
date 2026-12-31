part of '../ai_search.dart';

/// يحوّل السؤال إلى متجه يُقارن بمتجهات النصوص. لا يكتب نصًّا ولا جوابًا.
///
/// النموذج `model.onnx` يبنيه `tools/midad_index/build_model.py`، وناتجه جاهز
/// للمقارنة: 256 رقمًا مطبَّعة.
class QueryEncoder {
  QueryEncoder(this.directory);

  /// المجلد الذي فيه `model.onnx` و`tokenizer.json`.
  final String directory;

  /// دُرّب النموذج على تمييز السؤال من النص بهذه البادئة.
  static const _prefix = 'استعلام: ';
  static const _maxTokens = 64;

  Future<(SearchTokenizer, OrtSession)>? _loading;

  /// يرمي استثناءً إن نقص ملف أو تعذّر تشغيل النموذج، والنداء التالي يعيد
  /// المحاولة.
  Future<Float32List> encode(String question) async {
    final (tokenizer, session) = await _load();
    final ids = tokenizer.encode('$_prefix$question', limit: _maxTokens);
    final values = <OrtValue>[];
    try {
      final inputs = <String, OrtValue>{};
      for (final (name, data) in [
        ('input_ids', ids),
        ('attention_mask', List.filled(ids.length, 1)),
      ]) {
        final value = await OrtValue.fromList(Int64List.fromList(data), [
          1,
          ids.length,
        ]);
        values.add(value);
        inputs[name] = value;
      }
      final outputs = await session.run(inputs);
      values.addAll(outputs.values);
      final vector = await outputs['embedding']?.asFlattenedList();
      if (vector?.length != SectionSearch.dimension) {
        throw FormatException('Unexpected model output: ${vector?.length}');
      }
      return Float32List.fromList([
        for (final value in vector!) (value as num).toDouble(),
      ]);
    } finally {
      for (final value in values) {
        await value.dispose();
      }
    }
  }

  /// يفرّغ النموذج من الذاكرة. السؤال التالي يحمّله من جديد.
  Future<void> close() async {
    final loading = _loading;
    _loading = null;
    if (loading != null) await (await loading).$2.close();
  }

  Future<(SearchTokenizer, OrtSession)> _load() {
    return _loading ??= _open().onError<Object>((error, stack) {
      _loading = null;
      Error.throwWithStackTrace(error, stack);
    });
  }

  Future<(SearchTokenizer, OrtSession)> _open() async {
    final model = File('$directory/model.onnx');
    if (!model.existsSync()) {
      throw FileSystemException('Search model not found', model.path);
    }
    final path = '$directory/tokenizer.json';
    final tokenizer = await Isolate.run(
      () => SearchTokenizer.fromJson(
        json.decode(File(path).readAsStringSync()) as Map<String, dynamic>,
      ),
    );
    final session = await OnnxRuntime().createSession(
      model.path,
      options: OrtSessionOptions(intraOpNumThreads: 2),
    );
    return (tokenizer, session);
  }
}
