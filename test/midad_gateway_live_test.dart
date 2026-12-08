import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const enabled = bool.fromEnvironment('MIDAD_LIVE_TEST');
  test(
    'live gateway classifies a question into one category',
    () async {
      final result = await LlmService().chatCompletion(
        messages: [
          {'role': 'user', 'content': 'ما حكم الصلاة في الثوب النجس؟'},
        ],
        provider: LlmService.providers.first,
        mode: MidadMode.classify,
      );
      expect(result.content.trim(), 'fiqh');
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'live gateway ignores tools outside its allowlist',
    () async {
      final result = await LlmService().chatCompletion(
        messages: [
          {'role': 'user', 'content': 'Call lookup with query equal to الصبر.'},
        ],
        tools: [
          {
            'type': 'function',
            'function': {
              'name': 'lookup',
              'parameters': {'type': 'object', 'properties': {}},
            },
          },
        ],
        provider: LlmService.providers.first,
      );
      expect(result.hasToolCalls, isFalse);
      expect(result.content, isEmpty);
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test(
    'live gateway supports tool calls through the Flutter client',
    () async {
      final provider = LlmService.providers.firstWhere(
        (p) => p.id == 'zai-glm-4-5-flash',
      );
      final result = await LlmService().chatCompletion(
        messages: [
          {'role': 'user', 'content': 'ابحث في القرآن عن كلمة الصبر.'},
        ],
        tools: [
          {
            'type': 'function',
            'function': {
              'name': 'search_quran_text',
              'description': 'Search the Quran text',
              'parameters': {
                'type': 'object',
                'properties': {
                  'query': {'type': 'string'},
                },
                'required': ['query'],
              },
            },
          },
        ],
        provider: provider,
        forceToolUse: true,
      );
      expect(result.hasToolCalls, isTrue);
      expect(result.toolCalls.first.name, 'search_quran_text');
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 3)),
  );
  test(
    'live assistant retrieves a sourced Quran quotation',
    () async {
      final state = AiSearchState();
      state.selectedProvider.value = LlmService.providers.firstWhere(
        (p) => p.id == 'zai-glm-4-5-flash',
      );
      const query = 'اعرض نص الآية الأولى من سورة الفاتحة';
      state.addAssistantUserMessage(query);
      try {
        await UnifiedOrchestrator().handleUserMessage(
          userText: query,
          state: state,
        );
        expect(state.assistantError.value, isEmpty);
        final replies = state.assistantMessages
            .where((m) => m.isAssistant)
            .toList();
        expect(replies, isNotEmpty);
        expect(replies.last.quotations, isNotEmpty);
      } finally {
        state.searchTextEditing.dispose();
      }
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
