import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:dio/dio.dart';

/// رد خادم حقيقي محفوظ من `test/fixtures/midad`.
Map<String, dynamic> midadFixture(String name) =>
    jsonDecode(File('test/fixtures/midad/$name.json').readAsStringSync())
        as Map<String, dynamic>;

McpToolResult midadResult(String name) => McpToolResult.fromJson(
  midadFixture(name)['result'] as Map<String, dynamic>,
);

List<Quotation> midadExtract(
  String tool, {
  String? fixture,
  QuotationSource source = QuotationSource.tafsir,
  Map<String, dynamic> arguments = const {},
  int? limit,
}) => QuotationExtractor.extract(
  result: midadResult(fixture ?? tool),
  toolName: tool,
  source: source,
  arguments: arguments,
  limit: limit,
);

/// محلل الرموز الذي يبنيه `tools/midad_index` وينزّله التطبيق مع النموذج.
Map<String, dynamic> midadTokenizerJson() {
  final file = File('test/fixtures/midad/tokenizer.json.gz');
  return jsonDecode(utf8.decode(gzip.decode(file.readAsBytesSync())))
      as Map<String, dynamic>;
}

/// متجه سؤال محفوظ (float32) من `tools/midad_index/fixture.py`.
Float32List midadVector(Map<String, dynamic> search) =>
    base64Decode(search['vector'] as String).buffer.asFloat32List();

/// ترجمات ملف لغة من ملفات التطبيق.
Map<String, String> midadLocale(String code) =>
    (jsonDecode(File('assets/locales/$code.json').readAsStringSync())
            as Map<String, dynamic>)
        .map((key, value) => MapEntry(key, value is String ? value : ''));

/// يجيب طلبات Dio من دالة بدل الشبكة ويسجل ما أُرسل.
class FakeHttpAdapter implements HttpClientAdapter {
  FakeHttpAdapter(this.reply);

  final Future<ResponseBody> Function(RequestOptions request) reply;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return reply(options);
  }

  @override
  void close({bool force = false}) {}
}

Dio fakeDio(FakeHttpAdapter adapter) => Dio()..httpClientAdapter = adapter;

ResponseBody jsonReply(
  Object? body, {
  int status = 200,
  Map<String, String> headers = const {},
}) => ResponseBody.fromString(
  body is String ? body : jsonEncode(body),
  status,
  headers: {
    'content-type': ['application/json'],
    for (final MapEntry(:key, :value) in headers.entries) key: [value],
  },
);

typedef ToolHandler = McpToolResult Function(Map<String, dynamic> arguments);

/// خادم MCP وهمي؛ [handlers] أدواته، و[isDown] يجعل كل استدعاء يفشل.
class FakeMcp extends McpClient {
  FakeMcp(this.handlers, {this.isDown = false})
    : super(name: 'fake', endpoint: 'https://mcp.test');

  final Map<String, ToolHandler> handlers;
  final bool isDown;
  final calls = <(String, Map<String, dynamic>)>[];

  @override
  Future<McpToolResult> callTool(
    String tool,
    Map<String, dynamic> arguments,
  ) async {
    calls.add((tool, arguments));
    if (isDown) throw const McpException('down');
    return handlers[tool]!(arguments);
  }
}

/// بوابة وهمية تعيد [reply]: [MidadAnswer] يُعاد أو [LlmException] يُرمى.
class FakeLlm extends LlmService {
  FakeLlm(this.reply) : super(url: 'https://llm.test/v1/midad/chat');

  final Object reply;
  final questions = <String>[];
  final ratings = <(bool, List<String>, String?)>[];
  final histories = <List<Map<String, dynamic>>>[];

  @override
  Future<MidadAnswer> ask(
    String question, {
    List<Map<String, dynamic>> history = const [],
  }) async {
    questions.add(question);
    histories.add(history);
    if (reply is LlmException) throw reply;
    return reply as MidadAnswer;
  }

  @override
  Future<void> sendFeedback({
    required bool isHelpful,
    List<String> tools = const [],
    String? question,
  }) async {
    ratings.add((isHelpful, tools, question));
    if (reply is LlmException) throw reply;
  }
}

/// أداة نفّذتها البوابة، ونتيجتها من [fixture] (null: لم تصل إلى خادمها).
MidadCall midadCall(
  String tool, {
  String? fixture,
  QuotationSource source = QuotationSource.tafsir,
  Map<String, dynamic> arguments = const {},
}) => MidadCall(
  source: source,
  tool: tool,
  arguments: arguments,
  result: fixture == null ? null : midadResult(fixture),
);
