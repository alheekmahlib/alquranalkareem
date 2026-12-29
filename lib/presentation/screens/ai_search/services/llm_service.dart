part of '../ai_search.dart';

/// نوع طلب مداد. رسالة النظام لكل نوع يملكها الوسيط (Worker) لا التطبيق،
/// والوسيط يتجاهل أي رسالة `system` يرسلها العميل.
enum MidadMode {
  /// تصنيف السؤال: يعيد الوسيط كلمة تصنيف واحدة فقط.
  classify(Duration(seconds: 40)),

  /// حلقة الأدوات: يعيد الوسيط استدعاءات الأدوات فقط دون نص حر.
  answer(Duration(seconds: 75));

  const MidadMode(this.timeout);

  /// تتسع لمحاولتَي الوسيط (نموذجان: 15ث لكل تصنيف و30ث لكل إجابة) وزيادة.
  final Duration timeout;
}

/// عميل وسيط مداد (Cloudflare Worker).
///
/// الوسيط هو من يختار النموذج ويبدّله عند الفشل ويحتفظ بالمفاتيح؛ التطبيق
/// يرسل نوع الطلب والرسائل والأدوات فقط.
class LlmService {
  LlmService({this.url = gatewayUrl, Dio? dio}) : _dio = dio ?? Dio();

  /// Public HTTPS endpoint of the Cloudflare gateway (no credentials).
  static const gatewayUrl = String.fromEnvironment('MIDAD_GATEWAY_URL');

  final String url;
  final Dio _dio;

  /// يرسل طلباً إلى الوسيط، ويعيده مرة واحدة إن تعذّر الوصول إليه.
  ///
  /// رد 502 يعني أن الوسيط جرّب كل النماذج، و429 أن الحصة انتهت: لا تُعاد
  /// المحاولة فيهما ولا بعد انتهاء المهلة. يرمي [LlmException] عند الفشل.
  Future<LlmResponse> chatCompletion({
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>> tools = const [],
    bool forceToolUse = false,
    MidadMode mode = MidadMode.answer,
  }) async {
    if (Uri.tryParse(url)?.scheme != 'https') {
      throw const LlmException(LlmFailure.notConfigured);
    }
    final body = jsonEncode({
      'provider': 'auto',
      'mode': mode.name,
      'messages': messages,
      if (tools.isNotEmpty) ...{
        'tools': tools,
        // يمنع الاعتذار دون بحث في الجولة الأولى.
        'tool_choice': forceToolUse ? 'required' : 'auto',
      },
    });
    try {
      return await _send(body, mode);
    } on LlmException catch (e) {
      if (e.failure != LlmFailure.unreachable) rethrow;
      log('Gateway unreachable, retrying once', name: 'LlmService');
      return _send(body, mode);
    }
  }

  Future<LlmResponse> _send(String body, MidadMode mode) async {
    final Response<Object?> response;
    try {
      response = await _dio.post<Object?>(
        url,
        data: body,
        options: Options(
          contentType: Headers.jsonContentType,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: mode.timeout,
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
    if (status == 200) {
      if (response.data case final Map<String, dynamic> data) {
        return LlmResponse.fromJson(data);
      }
      throw const LlmException(LlmFailure.unexpected, 'unreadable response');
    }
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

/// سبب فشل طلب الوسيط، ومفتاح الرسالة التي يراها المستخدم.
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

// ─── نماذج بيانات الاستجابة (مطابقة لصيغة OpenAI) ────────────────────

/// نتيجة طلب chat/completion، تحوي الردّ النصي و/أو طلبات الأدوات.
class LlmResponse {
  final String content;
  final List<LlmToolCall> toolCalls;
  const LlmResponse({required this.content, this.toolCalls = const []});

  factory LlmResponse.fromJson(Map<String, dynamic> json) {
    final choices = (json['choices'] as List?) ?? [];
    if (choices.isEmpty) {
      return const LlmResponse(content: '');
    }
    final firstChoice = choices.first as Map<String, dynamic>;
    final message = (firstChoice['message'] as Map<String, dynamic>?) ?? {};
    final content = message['content']?.toString() ?? '';

    final rawToolCalls = message['tool_calls'] as List? ?? [];
    final toolCalls = rawToolCalls
        .map((t) => LlmToolCall.fromJson(t as Map<String, dynamic>))
        .toList();

    return LlmResponse(content: content, toolCalls: toolCalls);
  }

  bool get hasToolCalls => toolCalls.isNotEmpty;
}

/// طلب استدعاء أداة واحد من جانب النموذج.
class LlmToolCall {
  final String id;
  final String name;
  final Map<String, dynamic> arguments;

  const LlmToolCall({
    required this.id,
    required this.name,
    required this.arguments,
  });

  factory LlmToolCall.fromJson(Map<String, dynamic> json) {
    final function = (json['function'] as Map<String, dynamic>?) ?? {};
    final rawArgs = function['arguments'];
    Map<String, dynamic> args;
    if (rawArgs is String) {
      try {
        final decoded = jsonDecode(rawArgs);
        args = decoded is Map<String, dynamic>
            ? decoded
            : Map<String, dynamic>.from(decoded as Map);
      } catch (_) {
        args = {};
      }
    } else if (rawArgs is Map) {
      args = Map<String, dynamic>.from(rawArgs);
    } else {
      args = {};
    }
    return LlmToolCall(
      id: json['id']?.toString() ?? '',
      name: function['name']?.toString() ?? '',
      arguments: args,
    );
  }

  Map<String, dynamic> toOpenAiJson() => {
    'id': id,
    'type': 'function',
    'function': {'name': name, 'arguments': jsonEncode(arguments)},
  };
}
