import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'support.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

/// تخزين حقيقي في مجلد مؤقت. لـ `setUpAll`.
Future<void> initMidadStorage() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  PathProviderPlatform.instance = _Paths(
    Directory.systemTemp.createTempSync('midad_box').path,
  );
  await GetStorage.init();
}

/// بحث الإصدار السابق كأنه محمّل على الجهاز في الذاكرة.
class FakeOldSearch implements OldSearch {
  final sections = <String>{};
  bool model = false;

  @override
  Future<bool> hasSection(SearchSection section) async =>
      model && sections.contains(section.id);

  @override
  Future<List<double>> encode(String question) async => const [1];

  @override
  Future<List<SearchResult>> search(
    SearchSection section,
    String question,
    List<double> vector, {
    required int limit,
  }) async => [
    SearchResult(
      score: 1,
      sectionId: section.id,
      metadata: SearchMetadata(
        id: 0,
        preview: 'نص من الإصدار السابق',
        source: 'كتاب',
        author: '',
        type: 'old',
        reference: '1',
        details: {},
      ),
    ),
  ];

  @override
  Future<void> deleteSection(SearchSection section) async =>
      sections.remove(section.id);

  @override
  Future<void> deleteModel() async => model = false;

  @override
  Future<int> bytes() async => (model ? 80 : 0) + sections.length * 50;
}

/// يعيد متجه السؤال المحفوظ مع القسم التجريبي بدل تشغيل النموذج.
class FakeEncoder extends QueryEncoder {
  FakeEncoder(super.directory);

  static final Map<String, dynamic> saved =
      (jsonDecode(
                    File('test/fixtures/midad/section.json').readAsStringSync(),
                  )['searches']
                  as List)
              .first
          as Map<String, dynamic>;

  static String get question => saved['question'] as String;

  bool broken = false;
  int closed = 0;

  @override
  Future<Float32List> encode(String question) async {
    if (broken) throw Exception('the model does not run');
    return midadVector(saved);
  }

  @override
  Future<void> close() async => closed++;
}

/// جهاز تجريبي: ملفات حقيقية في مجلد مؤقت، والتنزيل من الذاكرة.
class FakeDevice {
  FakeDevice() {
    search = DeviceSearch(
      store: store,
      old: old,
      encoder: (directory) => encoder = FakeEncoder(directory)..broken = broken,
      modelFiles: [model],
    );
  }

  final folder = Directory.systemTemp.createTempSync('midad');
  final old = FakeOldSearch();
  final model = _file('model.onnx', utf8.encode('model'));
  final downloads = <String>[];

  /// أسماء الملفات التي ينقطع تنزيلها.
  final offline = <String>{};
  bool broken = false;
  FakeEncoder? encoder;
  late final DeviceSearch search;
  late final store = SearchFileStore(
    directory: '${folder.path}/v3',
    fetch: _fetch,
  );

  static final _data = File(
    'test/fixtures/midad/section.sqlite',
  ).readAsBytesSync();

  /// بصمة الملف ← محتواه.
  static final _content = <String, List<int>>{};

  static SearchFile _file(String name, List<int> content) {
    final digest = sha256.convert(content).toString();
    _content[digest] = content;
    return SearchFile(
      name: name,
      tag: 'test_v3',
      bytes: content.length,
      downloadBytes: gzip.encode(content).length,
      sha256: digest,
    );
  }

  /// قسم تجريبي. [content] غير محتوى قسم صالح: ملف بصمته صحيحة لكنه لا يعمل.
  static SearchSection section(String id, {List<int>? content}) =>
      SearchSection(
        id: id,
        titleKey: id,
        descriptionKey: id,
        file: _file('$id.sqlite', content ?? _data),
      );

  Future<File> _fetch(
    SearchFile file, {
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    downloads.add(file.name);
    onProgress?.call(0.5);
    if (offline.contains(file.name)) {
      throw DioException(requestOptions: RequestOptions());
    }
    return File('${folder.path}/${file.name}.gz')
      ..writeAsBytesSync(gzip.encode(_content[file.sha256]!));
  }

  void dispose() => folder.deleteSync(recursive: true);
}
