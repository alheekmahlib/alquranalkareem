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

ExtractionResult midadExtract(
  String tool, {
  String? fixture,
  QuotationSource source = QuotationSource.tafsir,
  Map<String, dynamic> arguments = const {},
  QuotationType? onlyType,
}) => QuotationExtractor.extract(
  result: midadResult(fixture ?? tool),
  toolName: tool,
  source: source,
  arguments: arguments,
  onlyType: onlyType,
);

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

/// خادم MCP وهمي؛ [tools] أدواته، و[isDown] يجعل تهيئته تفشل.
class FakeMcp extends McpClient {
  FakeMcp(this.handlers, {this.isDown = false})
    : super(name: 'fake', endpoint: 'https://mcp.test');

  final Map<String, ToolHandler> handlers;
  final bool isDown;
  final calls = <(String, Map<String, dynamic>)>[];

  @override
  List<McpTool> get tools => [
    for (final name in handlers.keys) McpTool(name: name),
  ];

  @override
  Future<void> ensureInitialized() async {
    if (isDown) throw const McpException('down');
  }

  @override
  Future<McpToolResult> callTool(
    String tool,
    Map<String, dynamic> arguments,
  ) async {
    calls.add((tool, arguments));
    return handlers[tool]!(arguments);
  }
}

/// نموذج وهمي: يصنّف بـ[category] ثم يعيد [rounds] بالترتيب.
class FakeLlm extends LlmService {
  FakeLlm(this.category, this.rounds) : super(url: 'https://llm.test');

  final String category;

  /// كل عنصر [LlmResponse] يُعاد أو [LlmException] يُرمى.
  final List<Object> rounds;
  final requests = <List<Map<String, dynamic>>>[];
  final offeredTools = <List<String>>[];
  final forced = <bool>[];

  @override
  Future<LlmResponse> chatCompletion({
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>> tools = const [],
    bool forceToolUse = false,
    MidadMode mode = MidadMode.answer,
  }) async {
    if (mode == MidadMode.classify) return LlmResponse(content: category);
    requests.add([...messages]);
    forced.add(forceToolUse);
    offeredTools.add([
      for (final tool in tools) (tool['function'] as Map)['name'] as String,
    ]);
    final next = rounds[requests.length - 1];
    if (next is LlmException) throw next;
    return next as LlmResponse;
  }
}

LlmResponse callTools(List<(String, Map<String, dynamic>)> calls) =>
    LlmResponse(
      content: 'نص كتبه النموذج',
      toolCalls: [
        for (final (index, (name, arguments)) in calls.indexed)
          LlmToolCall(id: 'c$index', name: name, arguments: arguments),
      ],
    );
