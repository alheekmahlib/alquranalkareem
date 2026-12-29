part of '../ai_search.dart';

/// عميل MCP Streamable HTTP واحد لكل خوادم مداد (JSON-RPC 2.0 فوق HTTP POST).
///
/// نقاط نهاية [heekmah] و[seerah] تُضبط عند البناء؛ وإن غابت فالعميل معطّل
/// ([isConfigured] = false). يرمي [McpException] عند أي فشل، ويعيد التهيئة
/// تلقائياً إن انتهت الجلسة أو فشلت تهيئة سابقة.
class McpClient {
  McpClient({required this.name, required this.endpoint, Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 60),
            ),
          );

  /// القرآن والتفسير وعلوم القرآن (مركز تفسير).
  static final tafsir = McpClient(
    name: 'tafsir',
    endpoint: 'https://mcp.tafsir.net/mcp',
  );

  /// الحديث والفقه والعقيدة (وجزء من السيرة).
  static final heekmah = McpClient(
    name: 'heekmah',
    endpoint: const String.fromEnvironment('HEEKMAH_MCP_ENDPOINT'),
  );

  /// السيرة والتاريخ وتراجم الرواة.
  static final seerah = McpClient(
    name: 'seerah',
    endpoint: const String.fromEnvironment('SEERAH_MCP_ENDPOINT'),
  );

  static const String _protocolVersion = '2025-06-18';

  /// اسم الخادم في السجلات فقط.
  final String name;
  final String endpoint;
  final Dio _dio;

  String? _sessionId;
  int _nextRequestId = 1;
  Future<void>? _initializing;

  List<McpTool> _tools = const [];

  /// أدوات الخادم؛ فارغة قبل نجاح [ensureInitialized].
  List<McpTool> get tools => _tools;

  bool get isConfigured => endpoint.isNotEmpty;

  /// مصافحة الخادم وجلب أدواته. آمنة للتكرار والتزامن، وتُعاد بعد أي فشل.
  Future<void> ensureInitialized() {
    if (_tools.isNotEmpty) return Future.value();
    return _initializing ??= _initialize().whenComplete(
      () => _initializing = null,
    );
  }

  Future<void> _initialize() async {
    if (!isConfigured) throw McpException('$name: endpoint is not configured');
    _sessionId = null;
    await _request('initialize', {
      'protocolVersion': _protocolVersion,
      'capabilities': <String, dynamic>{},
      'clientInfo': {'name': 'alquranalkareem', 'version': '1.0.0'},
    });
    await _post({'jsonrpc': '2.0', 'method': 'notifications/initialized'});
    final result = await _request('tools/list', const {});
    final tools = [
      for (final tool in result['tools'] as List? ?? const [])
        McpTool.fromJson(tool as Map<String, dynamic>),
    ];
    // قائمة فارغة تعني خادماً لم يجهز؛ لا تُحفظ كي تُعاد المحاولة لاحقاً.
    if (tools.isEmpty) throw McpException('$name: no tools');
    _tools = List.unmodifiable(tools);
    log('MCP tools loaded: ${tools.length}', name: 'Mcp.$name');
  }

  /// يستدعي أداة ويعيد نتيجتها. أخطاء الأداة نفسها تعود في
  /// [McpToolResult.isError]؛ أما فشل الاتصال أو البروتوكول فيرمي [McpException].
  Future<McpToolResult> callTool(
    String tool,
    Map<String, dynamic> arguments,
  ) async {
    await ensureInitialized();
    final params = {'name': tool, 'arguments': arguments};
    try {
      return McpToolResult.fromJson(await _request('tools/call', params));
    } on _McpSessionExpired {
      _tools = const [];
      await ensureInitialized();
      return McpToolResult.fromJson(await _request('tools/call', params));
    }
  }

  Future<Map<String, dynamic>> _request(
    String method,
    Map<String, dynamic> params,
  ) async {
    final id = _nextRequestId++;
    final response = await _post({
      'jsonrpc': '2.0',
      'id': id,
      'method': method,
      'params': params,
    });
    final status = response.statusCode ?? 0;
    // المواصفة: 404 لجلسة منتهية؛ وبعض الخوادم تعيد 400.
    if (_sessionId != null && (status == 404 || status == 400)) {
      throw _McpSessionExpired('$name: session expired');
    }
    if (status < 200 || status >= 300) {
      throw McpException('$name: $method failed with HTTP $status');
    }
    _sessionId = response.headers.value('mcp-session-id') ?? _sessionId;
    final message = _messageWithId(response.data ?? '', id);
    if (message['error'] case final Map error) {
      throw McpException('$name: $method failed: ${error['message']}');
    }
    if (message['result'] case final Map<String, dynamic> result) return result;
    throw McpException('$name: $method returned no result');
  }

  Future<Response<String>> _post(Map<String, dynamic> payload) async {
    try {
      return await _dio.post<String>(
        endpoint,
        data: jsonEncode(payload),
        options: Options(
          responseType: ResponseType.plain,
          validateStatus: (_) => true,
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json, text/event-stream',
            'MCP-Protocol-Version': _protocolVersion,
            'Mcp-Session-Id': ?_sessionId,
          },
        ),
      );
    } on DioException catch (e) {
      throw McpException('$name: ${e.type.name}');
    }
  }

  /// رسالة JSON-RPC ذات المعرّف [id] من جسم JSON أو SSE (قد تسبقها إشعارات).
  Map<String, dynamic> _messageWithId(String body, int id) {
    final candidates = body.trimLeft().startsWith('{')
        ? [body]
        : body.split(RegExp(r'\r?\n\r?\n')).map(_sseData);
    for (final candidate in candidates) {
      if (candidate.isEmpty) continue;
      try {
        final message = jsonDecode(candidate);
        if (message is Map<String, dynamic> && message['id'] == id) {
          return message;
        }
      } on FormatException {
        continue;
      }
    }
    throw McpException('$name: unreadable response');
  }

  static String _sseData(String event) => const LineSplitter()
      .convert(event)
      .where((line) => line.startsWith('data:'))
      .map((line) => line.substring(5).trimLeft())
      .join('\n');
}

/// وصف أداة MCP كما يرد من `tools/list`.
class McpTool {
  final String name;
  final String description;
  final Map<String, dynamic> inputSchema;

  const McpTool({
    required this.name,
    this.description = '',
    this.inputSchema = const {},
  });

  factory McpTool.fromJson(Map<String, dynamic> json) => McpTool(
    name: json['name'] as String? ?? '',
    description: json['description'] as String? ?? '',
    inputSchema: json['inputSchema'] as Map<String, dynamic>? ?? const {},
  );

  /// يحوّل الأداة إلى صيغة OpenAI function-calling لتمريرها للنموذج.
  Map<String, dynamic> toOpenAiFunction() => {
    'type': 'function',
    'function': {
      'name': name,
      'description': description,
      'parameters': inputSchema,
    },
  };
}

/// نتيجة استدعاء أداة MCP.
class McpToolResult {
  /// نص كل عنصر `content` على حدة: بعض الأدوات تعيد كائن JSON في كل عنصر،
  /// ودمجها يجعلها غير قابلة للفك.
  final List<String> parts;

  /// حقل `structuredContent` إن أرسله الخادم.
  final Map<String, dynamic>? structured;

  /// هل فشلت الأداة نفسها على الخادم؟
  final bool isError;

  const McpToolResult(this.parts, {this.structured, this.isError = false});

  factory McpToolResult.fromJson(Map<String, dynamic> json) => McpToolResult(
    [
      for (final item in json['content'] as List? ?? const [])
        if (item is Map && item['type'] == 'text')
          item['text']?.toString() ?? '',
    ],
    structured: json['structuredContent'] as Map<String, dynamic>?,
    isError: json['isError'] == true,
  );

  String get text => parts.join('\n');

  /// كائنات النتيجة، أو null إن كانت نصاً عادياً لا JSON.
  List<Map<String, dynamic>>? get objects {
    // FastMCP يلفّ القوائم والنصوص في {"result": …}.
    final value = structured?['result'];
    if (value is List) return value.whereType<Map<String, dynamic>>().toList();
    if (structured != null && !structured!.containsKey('result')) {
      return [structured!];
    }
    try {
      final decoded = [for (final part in parts) jsonDecode(part)];
      return [
        for (final item in decoded)
          if (item is List) ...item else item,
      ].whereType<Map<String, dynamic>>().toList();
    } on FormatException {
      return null;
    }
  }
}

/// فشل في الاتصال بخادم MCP أو في بروتوكوله.
class McpException implements Exception {
  final String message;
  const McpException(this.message);
  @override
  String toString() => 'McpException: $message';
}

class _McpSessionExpired extends McpException {
  const _McpSessionExpired(super.message);
}
