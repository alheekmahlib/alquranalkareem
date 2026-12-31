import 'dart:io';
import 'dart:typed_data';

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// مشغّل نماذج بديل: يسجل ما أُرسل إليه ويعيد [output].
class _FakeRuntime {
  final calls = <String>[];
  final tensors = <String, List<Object?>>{};
  List<double> output = List.filled(SectionSearch.dimension, 0.0625);
  String? failing;
  int open = 0;

  Future<Object?> handle(MethodCall call) async {
    calls.add(call.method);
    if (call.method == failing) {
      throw PlatformException(code: 'ORT_ERROR', message: call.method);
    }
    final arguments = call.arguments as Map;
    switch (call.method) {
      case 'createSession':
        return {
          'sessionId': 's',
          'inputNames': ['input_ids', 'attention_mask'],
          'outputNames': ['embedding'],
        };
      case 'createOrtValue':
        final id = 'v${open++}';
        tensors[id] = arguments['data'] as List<Object?>;
        return {
          'valueId': id,
          'dataType': arguments['sourceType'],
          'shape': arguments['shape'],
        };
      case 'runInference':
        open++;
        return {
          'embedding': [
            'out',
            'float32',
            [1, output.length],
          ],
        };
      case 'getOrtValueData':
        return {
          'data': Float32List.fromList(output),
          'shape': [1, output.length],
        };
      case 'releaseOrtValue':
        open--;
    }
    return null;
  }

  int count(String method) => calls.where((c) => c == method).length;
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('flutter_onnxruntime');
  late Directory folder;
  late _FakeRuntime runtime;
  late QueryEncoder encoder;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('midad');
    final tokenizer = File('test/fixtures/midad/tokenizer.json.gz');
    File(
      '${folder.path}/tokenizer.json',
    ).writeAsBytesSync(gzip.decode(tokenizer.readAsBytesSync()));
    File('${folder.path}/model.onnx').writeAsStringSync('model');
    runtime = _FakeRuntime();
    messenger.setMockMethodCallHandler(channel, runtime.handle);
    encoder = QueryEncoder(folder.path);
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    folder.deleteSync(recursive: true);
  });

  test('a question becomes one vector and nothing stays in memory', () async {
    final vector = await encoder.encode('ما حكم صيام يوم عرفة؟');
    expect(vector, hasLength(SectionSearch.dimension));
    expect(vector.first, 0.0625);
    final [ids, mask] = runtime.tensors.values.toList();
    expect((ids.first, ids.last), (2, 3));
    expect(mask, List.filled(ids.length, 1));
    expect(runtime.open, 0);
  });

  test('the model is loaded once for questions asked together', () async {
    await Future.wait([encoder.encode('الصلاة'), encoder.encode('الزكاة')]);
    await encoder.encode('الحج');
    expect(runtime.count('createSession'), 1);
  });

  test('a model that fails to load is an error, then tried again', () async {
    runtime.failing = 'createSession';
    await expectLater(encoder.encode('الصلاة'), throwsException);
    runtime.failing = null;
    expect(await encoder.encode('الصلاة'), isNotEmpty);
  });

  test('a failed run frees its inputs', () async {
    runtime.failing = 'runInference';
    await expectLater(encoder.encode('الصلاة'), throwsException);
    expect(runtime.open, 0);
  });

  test('a model of another size is refused', () async {
    runtime.output = List.filled(384, 0.1);
    await expectLater(encoder.encode('الصلاة'), throwsFormatException);
    expect(runtime.open, 0);
  });

  test('missing files are an error', () async {
    File('${folder.path}/model.onnx').deleteSync();
    await expectLater(
      encoder.encode('الصلاة'),
      throwsA(isA<FileSystemException>()),
    );
    expect(runtime.count('createSession'), 0);
  });

  test('closing frees the model and the next question loads it', () async {
    await encoder.encode('الصلاة');
    await encoder.close();
    expect(runtime.count('closeSession'), 1);
    await encoder.encode('الصلاة');
    expect(runtime.count('createSession'), 2);
  });
}
