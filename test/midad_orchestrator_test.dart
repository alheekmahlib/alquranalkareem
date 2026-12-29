import 'dart:ui' show Locale;

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'fixtures/midad/support.dart';

void main() {
  late AiSearchState state;

  setUp(() {
    Get.testMode = true;
    Get.clearTranslations();
    Get.addTranslations({'ar': midadLocale('ar')});
    Get.locale = const Locale('ar');
    state = AiSearchState();
  });
  tearDown(() => state.searchTextEditing.dispose());

  ToolHandler reply(String fixture) =>
      (_) => midadResult(fixture);

  Future<ChatMessage?> ask(
    FakeLlm llm, {
    FakeMcp? tafsir,
    FakeMcp? heekmah,
    FakeMcp? seerah,
    String? Function(int, int)? ayahText,
  }) async {
    state.addAssistantUserMessage('سؤال');
    await UnifiedOrchestrator(
      llm: llm,
      tafsir: tafsir ?? FakeMcp({}, isDown: true),
      heekmah: heekmah ?? FakeMcp({}, isDown: true),
      seerah: seerah ?? FakeMcp({}, isDown: true),
      ayahText: ayahText,
    ).handleUserMessage(userText: 'سؤال', state: state);
    expect(state.isAssistantThinking.value, isFalse);
    expect(state.currentToolName.value, isEmpty);
    final last = state.assistantMessages.last;
    return last.isAssistant ? last : null;
  }

  test('shows the texts and where they came from, not the model', () async {
    final llm = FakeLlm('quran', [
      callTools([
        ('fetch_tafsir', {'surah': 2, 'ayah': 255}),
      ]),
      const LlmResponse(content: 'فتوى من النموذج'),
    ]);
    final message = await ask(
      llm,
      tafsir: FakeMcp({'fetch_tafsir': reply('fetch_tafsir')}),
    );
    expect(message!.quotations, hasLength(1));
    expect(message.report!.searched, {MidadSection.tafsir});
    expect(message.content, contains('بُحث في: التفسير'));
    expect(message.content, contains('النصوص المعروضة: 1'));
    expect(message.content, isNot(contains('النموذج')));
    expect(llm.forced, [true, false]);
    expect(llm.requests, hasLength(2));
  });

  test(
    'a failed tool is reported to the model and the search goes on',
    () async {
      final llm = FakeLlm('quran', [
        callTools([
          ('fetch_tafsir', {'surah': 2, 'ayah': 255}),
          ('get_root_stats', {'root': 'صبر'}),
        ]),
        callTools([
          ('fetch_tafsir', {'surah': 2, 'ayah': 255, 'part': 1}),
        ]),
      ]);
      final message = await ask(
        llm,
        tafsir: FakeMcp({
          'fetch_tafsir': (args) => midadResult(
            args.containsKey('part')
                ? 'fetch_tafsir'
                : 'fetch_tafsir_bad_source',
          ),
          'get_root_stats': (_) => throw const McpException('timeout'),
        }),
      );
      final toolReplies = llm.requests.last
          .where((m) => m['role'] == 'tool')
          .map((m) => m['content'] as String)
          .toList();
      expect(toolReplies.first, contains('فشلت الأداة'));
      expect(message!.quotations, hasLength(1));
      expect(message.report!.unavailable, {MidadSection.quranSciences});
      expect(message.content, contains('تعذّر الوصول إلى: علوم القرآن'));
      // جولتان فقط: لا نداء ثالثاً لصياغة إجابة.
      expect(llm.requests, hasLength(2));
    },
  );

  test('texts already found survive a model failure', () async {
    final message = await ask(
      FakeLlm('quran', [
        callTools([
          ('fetch_ayah', {'surah': 112, 'ayah': 1}),
        ]),
        const LlmException(LlmFailure.overloaded),
      ]),
      tafsir: FakeMcp({'fetch_ayah': reply('fetch_ayah')}),
    );
    expect(message!.quotations, isNotEmpty);
    expect(state.assistantError.value, isEmpty);
  });

  test('a model failure before any search is an error message', () async {
    final message = await ask(
      FakeLlm('quran', [const LlmException(LlmFailure.rateLimited)]),
      tafsir: FakeMcp({'fetch_ayah': reply('fetch_ayah')}),
    );
    expect(message, isNull);
    expect(state.assistantError.value, 'assistantRateLimit'.tr);
  });

  test('one server down does not stop the others', () async {
    final message = await ask(
      FakeLlm('fiqh', [
        callTools([
          ('search_all_sections', {'query': 'الصلاة'}),
        ]),
        const LlmResponse(content: ''),
      ]),
      tafsir: FakeMcp({}, isDown: true),
      heekmah: FakeMcp({'search_all_sections': reply('search_all_sections')}),
    );
    expect(message!.report!.searched, {MidadSection.fiqh});
    expect(
      message.report!.unavailable,
      containsAll({MidadSection.quran, MidadSection.tafsir}),
    );
    expect(message.report!.isRuling, isTrue);
    expect(
      message.quotations.map((q) => q.type),
      everyElement(QuotationType.fiqh),
    );
  });

  test('all servers down is a connection error', () async {
    final message = await ask(FakeLlm('quran', []));
    expect(message, isNull);
    expect(state.assistantError.value, 'assistantMcpError'.tr);
  });

  test('a search without results says where it looked', () async {
    final message = await ask(
      FakeLlm('quran', [
        callTools([
          ('search_quran_text', {'query': 'زقلط'}),
        ]),
        const LlmResponse(content: ''),
      ]),
      tafsir: FakeMcp({'search_quran_text': reply('search_quran_text_empty')}),
    );
    expect(message!.quotations, isEmpty);
    expect(message.content, contains('بُحث في: القرآن الكريم'));
    expect(message.content, contains('midadReportNothing'.tr));
  });

  test('seerah falls back to the sections server', () async {
    final heekmah = FakeMcp({
      'search_all_sections': reply('search_all_sections'),
    });
    await ask(
      FakeLlm('seerah', [
        callTools([
          ('search_all_sections', {'query': 'بدر'}),
        ]),
        const LlmResponse(content: ''),
      ]),
      heekmah: heekmah,
    );
    expect(heekmah.calls, hasLength(1));
  });

  test('repeated and unknown calls are not executed', () async {
    final tafsir = FakeMcp({'fetch_ayah': reply('fetch_ayah')});
    final message = await ask(
      FakeLlm('quran', [
        callTools([
          ('fetch_ayah', {'surah': 112, 'ayah': 1}),
          ('invented_tool', {}),
        ]),
        callTools([
          ('fetch_ayah', {'surah': 112, 'ayah': 1}),
        ]),
      ]),
      tafsir: tafsir,
    );
    expect(tafsir.calls, hasLength(1));
    final identities = message!.quotations.map((q) => q.identity);
    expect(identities.toSet().length, identities.length);
  });

  test('common tafsir names are mapped to the server names', () async {
    final tafsir = FakeMcp({'fetch_tafsir': reply('fetch_tafsir')});
    await ask(
      FakeLlm('quran', [
        callTools([
          (
            'fetch_tafsir',
            {
              'surah': 2,
              'ayah': 255,
              'sources': ['al-Tabari', 'Ibn Kathir', "al-Sa'di", 'qurtubi'],
            },
          ),
        ]),
        const LlmResponse(content: ''),
      ]),
      tafsir: tafsir,
    );
    expect(tafsir.calls.single.$2['sources'], [
      'tabary',
      'katheer',
      'saadi',
      'qurtubi',
    ]);
  });

  test('a source index is shown only when nothing else was found', () async {
    final tafsir = FakeMcp({
      'list_tafsir_sources': reply('list_tafsir_sources'),
      'fetch_tafsir': reply('fetch_tafsir'),
    });
    final withText = await ask(
      FakeLlm('quran', [
        callTools([('list_tafsir_sources', {})]),
        callTools([
          ('fetch_tafsir', {'surah': 2, 'ayah': 255}),
        ]),
      ]),
      tafsir: tafsir,
    );
    expect(withText!.quotations.single.toolName, 'fetch_tafsir');
    final alone = await ask(
      FakeLlm('quran', [
        callTools([('list_tafsir_sources', {})]),
        const LlmResponse(content: ''),
      ]),
      tafsir: tafsir,
    );
    expect(alone!.quotations.single.toolName, 'list_tafsir_sources');
  });

  test('ayahs use the vocalised mushaf text when it is loaded', () async {
    Future<Quotation> shown(String? Function(int, int) ayahText) async {
      final message = await ask(
        FakeLlm('quran', [
          callTools([
            ('fetch_ayah', {'surah': 112, 'ayah': 1}),
          ]),
          const LlmResponse(content: ''),
        ]),
        tafsir: FakeMcp({'fetch_ayah': reply('fetch_ayah')}),
        ayahText: ayahText,
      );
      return message!.quotations.first;
    }

    final fromMushaf = await shown(
      (surah, ayah) => '$surah:$ayah' == '112:1' ? 'قُلۡ هُوَ ٱللَّهُ' : null,
    );
    expect(fromMushaf.text, 'قُلۡ هُوَ ٱللَّهُ');
    expect(fromMushaf.attribution, 'سورة الإخلاص — آية 1');
    expect((await shown((_, _) => null)).text, 'قل هو الله أحد');
  });

  test('fixed refusals never search', () async {
    for (final category in ['sectarian', 'off_topic']) {
      final tafsir = FakeMcp({'fetch_ayah': reply('fetch_ayah')});
      final message = await ask(FakeLlm(category, []), tafsir: tafsir);
      expect(message!.report, isNull);
      expect(tafsir.calls, isEmpty);
    }
  });

  test('a closed conversation receives nothing', () async {
    state.addAssistantUserMessage('سؤال');
    await UnifiedOrchestrator(
      llm: FakeLlm('quran', []),
      tafsir: FakeMcp({'fetch_ayah': reply('fetch_ayah')}),
      heekmah: FakeMcp({}),
      seerah: FakeMcp({}),
    ).handleUserMessage(userText: 'سؤال', state: state, isCurrent: () => false);
    expect(state.assistantMessages, hasLength(1));
    expect(state.assistantError.value, isEmpty);
  });

  test('the next part is asked for with the same source', () async {
    final first = midadExtract('fetch_tafsir').quotations.single;
    final tafsir = FakeMcp({'fetch_tafsir': reply('fetch_tafsir')});
    final orchestrator = UnifiedOrchestrator(tafsir: tafsir);
    // الخادم أعاد الجزء الأول نفسه: لا يُعرض على أنه التالي.
    expect(await orchestrator.fetchNextPart(first), isNull);
    expect(tafsir.calls.single.$2, {
      'surah': 2,
      'ayah': 255,
      'sources': ['saadi'],
      'part': 2,
    });
  });

  test('a follow-up question knows which ayahs were shown', () async {
    await ask(
      FakeLlm('quran', [
        callTools([
          ('search_quran_text', {'query': 'صبر'}),
        ]),
        const LlmResponse(content: ''),
      ]),
      tafsir: FakeMcp({'search_quran_text': reply('search_quran_text')}),
    );
    final quotation = state.assistantMessages.last.quotations.first;
    final history = state.assistantMessagesToOpenAi().last['content'] as String;
    expect(history, contains('${quotation.surah}:${quotation.ayah}'));
    expect(history, isNot(contains(quotation.text)));
  });
}
