part of '../ai_search.dart';

/// نموذج بيانات يمثل مزوّد LLM واحد (OpenAI-compatible).
///
/// الطلبات تمر كلها عبر وسيط مداد (Cloudflare Worker) الذي يحتفظ بمفاتيح
/// المزودين كأسرار على الخادم؛ التطبيق يرسل معرّف المزود فقط ولا يملك أي مفتاح.
class LlmProvider {
  /// معرّف فريد (يُستخدم للحفظ في GetStorage).
  final String id;

  /// الاسم المعروض في القائمة المنسدلة.
  final String displayName;

  /// الرابط الأساسي للمزود (بدون /chat/completions).
  final String baseUrl;

  /// معرّف النموذج كما يتوقعه المزود.
  final String model;

  /// هل النموذج مجاني وغير محدود؟ (يؤثر على أولوية الـ fallback).
  final bool isFreeUnlimited;

  /// هل النموذج يدعم function calling (tools) بشكل موثوق؟
  /// النماذج التي لا تدعم tools تُستبعد من fallback عند طلبات tool calling.
  final bool supportsTools;

  const LlmProvider({
    required this.id,
    required this.displayName,
    required this.baseUrl,
    required this.model,
    this.isFreeUnlimited = false,
    this.supportsTools = true,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is LlmProvider && other.id == id);

  @override
  int get hashCode => id.hashCode;

  /// هل تم إعداد وسيط مداد؟ المفاتيح تبقى على الخادم.
  bool get hasKey => LlmService.gatewayUrl.isNotEmpty;
}

/// نوع طلب مداد. رسالة النظام لكل نوع يملكها الوسيط (Worker) لا التطبيق،
/// والوسيط يتجاهل أي رسالة `system` يرسلها العميل.
enum MidadMode {
  /// تصنيف السؤال: يعيد الوسيط كلمة تصنيف واحدة فقط.
  classify,

  /// حلقة الأدوات: يعيد الوسيط استدعاءات الأدوات فقط دون نص حر.
  answer,
}

/// عميل LLM عام متعدد المزودين (جميعهم OpenAI-compatible).
///
/// يرسل طلبات `/chat/completions` مع دعم `tools` (function-calling) ومعالجة
/// `tool_calls` في الرد. يستخدم Dio مباشرة. يدعم التبديل بين المزودين
/// وfallback تلقائي عند فشل المزود المختار.
class LlmService {
  /// Public HTTPS endpoint of the Cloudflare gateway (no credentials).
  static const gatewayUrl = String.fromEnvironment('MIDAD_GATEWAY_URL');

  LlmService._();
  static final LlmService _instance = LlmService._();
  factory LlmService() => _instance;

  /// قائمة المزودين المدعومين (الترتيب = ترتيب الظهور في القائمة + fallback).
  ///
  /// Mistral Small أولاً (سريع جداً + أدوات ممتازة)، ثم z.ai كشبكة أمان
  /// غير محدودة عند نفاد سقف Mistral الشهري، ثم باقي الخيارات.
  /// ملاحظة: Groq محذوفة لأن حد TPM المنخفض (6000) يفشل مع system prompt الطويل
  /// وقائمة الأدوات الـ17.
  static const List<LlmProvider> providers = [
    // ── Mistral: الافتراضي — سريع جداً، فئة مجانية دائمة، يدعم tools ──
    LlmProvider(
      id: 'mistral-small',
      displayName: 'Mistral Small (Mistral AI)',
      baseUrl: 'https://api.mistral.ai/v1',
      model: 'mistral-small-latest',
    ),
    // ── z.ai: شبكة أمان — مجاني تماماً وغير محدود ──
    LlmProvider(
      id: 'zai-glm-4-5-flash',
      displayName: 'GLM 4.5 Flash (z.ai)',
      baseUrl: 'https://api.z.ai/api/paas/v4',
      model: 'glm-4.5-flash',
      isFreeUnlimited: true,
    ),
    LlmProvider(
      id: 'zai-glm-4-7-flash',
      displayName: 'GLM 4.7 Flash (z.ai)',
      baseUrl: 'https://api.z.ai/api/paas/v4',
      model: 'glm-4.7-flash',
      isFreeUnlimited: true,
    ),
    // ─ـ خيارات إضافية ──
    LlmProvider(
      id: 'mistral-medium',
      displayName: 'Mistral Medium (Mistral AI)',
      baseUrl: 'https://api.mistral.ai/v1',
      model: 'mistral-medium-latest',
    ),
    LlmProvider(
      id: 'nemotron',
      displayName: 'Nemotron Ultra 550B (OpenRouter)',
      baseUrl: 'https://openrouter.ai/api/v1',
      model: 'nvidia/nemotron-3-ultra-550b-a55b:free',
      // Nemotron لا يدعم function calling بشكل موثوق — يكتب tool_calls كنص خام.
      supportsTools: false,
    ),
  ];

  /// المزود الافتراضي: أول مزود له مفتاح (الأولوية لـ z.ai المجاني غير المحدود).
  static LlmProvider get defaultProvider {
    for (final p in providers) {
      if (p.hasKey) return p;
    }
    // لا مفاتيح على الإطلاق — نرجع z.ai ليُظهر رسالة خطأ واضحة عند الاستخدام.
    return providers.first;
  }

  /// المزودون المتاحون عند إعداد وسيط مداد.
  static List<LlmProvider> get availableProviders =>
      providers.where((p) => p.hasKey).toList();

  /// يرسل طلب إكمال محادثة مع fallback تلقائي بين المزودين المتاحين.
  ///
  /// يبدأ بـ [provider] المختار، وإن فشل (429/401/404/503/400) يجرّب بقية
  /// المزودين الذين لهم مفاتيح حتى ينجح أحدهم.
  ///
  /// [onFallback] يُستدعى (مع المزود الناجح) عند نجاح fallback — يُستخدم
  /// لتحديث القائمة وإظهار تنبيه للمستخدم.
  Future<LlmResponse> chatCompletion({
    required List<Map<String, dynamic>> messages,
    List<Map<String, dynamic>> tools = const [],
    required LlmProvider provider,
    void Function(LlmProvider fallbackProvider)? onFallback,
    bool forceToolUse = false,
    MidadMode mode = MidadMode.answer,
  }) async {
    // ابنِ قائمة المحاولة: المختار أولاً، ثم بقية المزودين المتاحين.
    // عند طلب tool calling، استبعد النماذج التي لا تدعم tools (تكتبها كنص خام).
    final wantsTools = tools.isNotEmpty;
    final candidates = <LlmProvider>[
      if (!wantsTools || provider.supportsTools) provider,
    ];
    for (final p in availableProviders) {
      if (candidates.contains(p)) continue;
      if (wantsTools && !p.supportsTools) continue;
      candidates.add(p);
    }

    Object? lastError;
    for (final candidate in candidates) {
      try {
        final response = await _callOnce(
          provider: candidate,
          messages: messages,
          tools: tools,
          forceToolUse: forceToolUse,
          mode: mode,
        );
        // لو نجح نموذج غير المختار → أبلغ عن الـ fallback.
        if (candidate.id != provider.id) {
          onFallback?.call(candidate);
        }
        return response;
      } on _RetryableLlmError catch (e) {
        log(
          'Provider ${candidate.id} unavailable (${e.code}), trying next…',
          name: 'LlmService',
        );
        lastError = e;
        continue;
      }
    }
    if (lastError is LlmException) throw lastError;
    throw const LlmException('تعذّر الوصول إلى وسيط مداد أو أي نموذج متاح.');
  }

  /// ينفّذ طلباً واحداً لمزود محدد.
  Future<LlmResponse> _callOnce({
    required LlmProvider provider,
    required List<Map<String, dynamic>> messages,
    required List<Map<String, dynamic>> tools,
    bool forceToolUse = false,
    MidadMode mode = MidadMode.answer,
  }) async {
    if (gatewayUrl.isEmpty || Uri.tryParse(gatewayUrl)?.scheme != 'https') {
      throw const LlmException('وسيط مداد غير مُهيّأ. يرجى المحاولة لاحقاً.');
    }
    final body = <String, dynamic>{
      'model': provider.model,
      'provider': provider.id,
      'mode': mode.name,
      'messages': messages,
      // temperature=0 يجعل النموذج حتمياً (deterministic) — لا هلوسة ولا إفتاء
      // من تفكيره. ضروري لتطبيق إسلامي.
      'temperature': 0,
      // frequency_penalty يكسر حلقات التكرار (degeneration) التي تُقع فيها
      // النماذج الصغيرة مع temperature=0 (مثل 1.0.0.0.0... أو تكرار البريد).
      // يعاقب تكرار الـ tokens السابقة دون تشجيع الإبداع أو الإفتاء.
      'frequency_penalty': 0.6,
      // حدٌّ علوي لإكمال الجملة: المقدمة قصيرة (لا نصوص منقولة — هي منفصلة).
      'max_tokens': 2048,
    };
    if (tools.isNotEmpty) {
      body['tools'] = tools;
      // forceToolUse: أجبر النموذج على استدعاء أداة واحدة على الأقل بدل الإجابة
      // مباشرةً من ذاكرته. ضروري لمنع الاعتذار دون بحث في الجولة الأولى.
      body['tool_choice'] = forceToolUse ? 'required' : 'auto';
    }
    // عطّل «التفكير الداخلي» (reasoning) لمزودي z.ai لأنه يسبب تأخيراً كبيراً
    // (دقائق) مع حلقة الأدوات. الاختبار أظهر تسريعاً 10×+ مع تعطيله.
    if (provider.baseUrl.contains('z.ai')) {
      body['thinking'] = {'type': 'disabled'};
    }

    final dio = Dio(
      BaseOptions(
        baseUrl: gatewayUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 120),
        validateStatus: (_) => true,
      ),
    );

    final response = await dio.post(
      '',
      data: jsonEncode(body),
      options: Options(
        headers: {'Content-Type': 'application/json'},
        responseType: ResponseType.json,
      ),
    );

    // DEBUG: اطبع tool_choice المرسل للتحقق.
    log(
      'LLM request to ${provider.id}: tool_choice=${body['tool_choice']}, '
      'tools=${tools.length}, forceToolUse=$forceToolUse',
      name: 'LlmService',
    );

    final status = response.statusCode ?? 0;
    // أخطاء "جرّب مزوّداً آخر" (بما فيها 400 للنماذج المستغنى عنها).
    if (status == 400 ||
        status == 404 ||
        status == 429 ||
        status == 503 ||
        status == 402) {
      throw _RetryableLlmError(
        code: status,
        message: _extractErrorMessage(response.data),
      );
    }
    if (status >= 400) {
      throw LlmException(
        '${provider.displayName} error $status: ${_extractErrorMessage(response.data)}',
      );
    }

    final data = response.data as Map<String, dynamic>;
    return LlmResponse.fromJson(data);
  }

  /// يستخرج نص رسالة الخطأ من جسم ردّ المزود.
  String _extractErrorMessage(dynamic errBody) {
    if (errBody is Map) {
      final err = errBody['error'];
      if (err is Map) return err['message']?.toString() ?? '';
      return err.toString();
    }
    return errBody?.toString() ?? '';
  }
}

// ─── نماذج بيانات الاستجابة (مطابقة لصيغة OpenAI) ────────────────────

/// نتيجة طلب chat/completion، تحوي الردّ النصي و/أو طلبات الأدوات.
class LlmResponse {
  final String content;
  final List<LlmToolCall> toolCalls;
  final String model;

  const LlmResponse({
    required this.content,
    required this.toolCalls,
    required this.model,
  });

  factory LlmResponse.fromJson(Map<String, dynamic> json) {
    final choices = (json['choices'] as List?) ?? [];
    if (choices.isEmpty) {
      return const LlmResponse(content: '', toolCalls: [], model: '');
    }
    final firstChoice = choices.first as Map<String, dynamic>;
    final message = (firstChoice['message'] as Map<String, dynamic>?) ?? {};
    final content = message['content']?.toString() ?? '';

    final rawToolCalls = message['tool_calls'] as List? ?? [];
    final toolCalls = rawToolCalls
        .map((t) => LlmToolCall.fromJson(t as Map<String, dynamic>))
        .toList();

    return LlmResponse(
      content: content,
      toolCalls: toolCalls,
      model: json['model']?.toString() ?? '',
    );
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
}

/// استثناء خاص بأخطاء LLM.
class LlmException implements Exception {
  final String message;
  const LlmException(this.message);
  @override
  String toString() => 'LlmException: $message';
}

/// خطأ قابل لإعادة المحاولة بمزوّد آخر (429، 503، 404، 402).
class _RetryableLlmError extends LlmException {
  final int code;
  const _RetryableLlmError({required this.code, required String message})
    : super('LLM error $code: $message');
}
