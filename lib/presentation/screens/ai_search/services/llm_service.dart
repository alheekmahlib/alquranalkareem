part of '../ai_search.dart';

/// عميل بوابة مداد (Cloudflare Worker).
///
/// البوابة تفهم السؤال وتبحث في خوادم الكتب وتستبعد ما لا صلة له به، ثم تعيد
/// نتائج البحث كما جاءت من خوادمها. النموذج لا يكتب شيئاً يصل إلى التطبيق.
class LlmService {
  LlmService({this.url = gatewayUrl, Dio? dio}) : _dio = dio ?? Dio();

  /// Public HTTPS endpoint of the Cloudflare gateway (no credentials).
  static const gatewayUrl = String.fromEnvironment('MIDAD_GATEWAY_URL');

  /// يتسع لنداءَي النموذج (نموذجان لكل نداء) والبحث بينهما.
  static const _askTimeout = Duration(seconds: 90);
  static const _feedbackTimeout = Duration(seconds: 15);

  /// الرابط المضبوط عند البناء ينتهي بـ`/chat`، والمسارات الأخرى بجانبه.
  final String url;
  final Dio _dio;

  /// يسأل البوابة، ويعيد الطلب مرة واحدة إن تعذّر الوصول إليها.
  ///
  /// [history] الرسائل السابقة لفهم أسئلة المتابعة. يرمي [LlmException] عند
  /// الفشل؛ ولا يُعاد الطلب بعد انتهاء المهلة أو بلوغ الحد.
  Future<MidadAnswer> ask(
    String question, {
    List<Map<String, dynamic>> history = const [],
  }) async {
    final body = {
      'question': question,
      if (history.isNotEmpty) 'history': history,
    };
    Object? reply;
    try {
      reply = await _post('ask', body, _askTimeout);
    } on LlmException catch (e) {
      if (e.failure != LlmFailure.unreachable) rethrow;
      log('Gateway unreachable, retrying once', name: 'LlmService');
      reply = await _post('ask', body, _askTimeout);
    }
    if (reply case {'calls': List _}) {
      return MidadAnswer.fromJson(reply as Map<String, dynamic>);
    }
    throw const LlmException(LlmFailure.unexpected, 'unreadable response');
  }

  /// يرسل تقييم إجابة. [question] لا يُمرَّر إلا بموافقة المستخدم على إرساله.
  Future<void> sendFeedback({
    required bool isHelpful,
    List<String> tools = const [],
    String? question,
  }) => _post('feedback', {
    'helpful': isHelpful,
    'tools': tools,
    if (question != null) ...{'question': question, 'consent': true},
  }, _feedbackTimeout);

  Future<Object?> _post(
    String path,
    Map<String, dynamic> body,
    Duration timeout,
  ) async {
    final endpoint = Uri.tryParse(url);
    if (endpoint?.scheme != 'https') {
      throw const LlmException(LlmFailure.notConfigured);
    }
    final Response<Object?> response;
    try {
      response = await _dio.postUri<Object?>(
        endpoint!.resolve(path),
        data: jsonEncode(body),
        options: Options(
          contentType: Headers.jsonContentType,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: timeout,
          validateStatus: (_) => true,
        ),
      );
    } on DioException catch (e) {
      throw LlmException(
        e.type == DioExceptionType.receiveTimeout
            ? LlmFailure.overloaded
            : LlmFailure.unreachable,
        e.type.name,
      );
    }
    final status = response.statusCode ?? 0;
    if (status == 200) return response.data;
    throw LlmException(switch (status) {
      429 => LlmFailure.rateLimited,
      413 => LlmFailure.tooLarge,
      502 || 503 => LlmFailure.overloaded,
      // أخطاء حافة Cloudflare العابرة (500 و504 و520–527).
      >= 500 => LlmFailure.unreachable,
      _ => LlmFailure.unexpected,
    }, 'HTTP $status');
  }
}

/// سبب فشل طلب البوابة، ومفتاح الرسالة التي يراها المستخدم.
enum LlmFailure {
  notConfigured('assistantInvalidKey'),
  unreachable('assistantMcpError'),
  rateLimited('assistantRateLimit'),
  overloaded('assistantOverloaded'),
  tooLarge('assistantTooLarge'),
  unexpected('assistantGenericError');

  const LlmFailure(this.messageKey);
  final String messageKey;
}

class LlmException implements Exception {
  const LlmException(this.failure, [this.detail = '']);

  final LlmFailure failure;

  /// تفصيل تقني للسجل، لا يُعرض للمستخدم.
  final String detail;

  @override
  String toString() => 'LlmException: ${failure.name} $detail';
}

/// سبب امتناع مداد عن سؤال خارج نطاقه.
enum MidadRefusal { sectarian, offTopic }

/// رد البوابة على سؤال: الأدوات التي نُفّذت ونتائجها.
class MidadAnswer {
  const MidadAnswer({
    this.refusal,
    this.isReviewed = true,
    this.calls = const [],
  });

  factory MidadAnswer.fromJson(Map<String, dynamic> json) => MidadAnswer(
    refusal: switch (json['refused']) {
      null => null,
      'sectarian' => MidadRefusal.sectarian,
      _ => MidadRefusal.offTopic,
    },
    isReviewed: json['reviewed'] == true,
    calls: [
      for (final call in json['calls'] as List)
        if (call is Map<String, dynamic>) ?MidadCall.tryParse(call),
    ],
  );

  final MidadRefusal? refusal;

  /// هل فحص نموذجٌ صلة نتائج البحث بالسؤال؟
  final bool isReviewed;

  final List<MidadCall> calls;
}

/// أداة نفّذتها البوابة. [result] فارغة إن تعذّر على البوابة الوصول إلى
/// خادمها، فينفّذها التطبيق بنفسه.
class MidadCall {
  const MidadCall({
    required this.source,
    required this.tool,
    this.arguments = const {},
    this.result,
  });

  /// null لخادم لا يعرفه هذا الإصدار من التطبيق.
  static MidadCall? tryParse(Map<String, dynamic> json) {
    final source = QuotationSource.values.asNameMap()[json['source']];
    final tool = json['tool'];
    if (source == null || tool is! String) return null;
    return MidadCall(
      source: source,
      tool: tool,
      arguments: json['arguments'] as Map<String, dynamic>? ?? const {},
      result: switch (json['result']) {
        final Map<String, dynamic> result => McpToolResult.fromJson(result),
        _ => null,
      },
    );
  }

  final QuotationSource source;
  final String tool;
  final Map<String, dynamic> arguments;
  final McpToolResult? result;
}
