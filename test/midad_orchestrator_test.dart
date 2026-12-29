import 'dart:ui' show Locale;

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'fixtures/midad/support.dart';

const _down = LlmException(LlmFailure.unreachable);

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

  /// رد المساعد، أو null إن ظهرت رسالة خطأ. ما لم يُمرَّر من الخوادم متعطل.
  Future<ChatMessage?> ask(
    FakeLlm llm, {
    String question = 'ما مبطلات الصيام؟',
    FakeMcp? tafsir,
    FakeMcp? heekmah,
    FakeMcp? seerah,
    String? Function(int, int)? ayahText,
    Future<DeviceSearchResult?> Function(String)? searchDevice,
  }) async {
    state.addAssistantUserMessage(question);
    await UnifiedOrchestrator(
      llm: llm,
      tafsir: tafsir ?? FakeMcp({}, isDown: true),
      heekmah: heekmah ?? FakeMcp({}, isDown: true),
      seerah: seerah ?? FakeMcp({}, isDown: true),
      ayahText: ayahText,
      searchDevice: searchDevice,
    ).handleUserMessage(userText: question, state: state);
    expect(state.isAssistantThinking.value, isFalse);
    expect(state.currentToolName.value, isEmpty);
    final last = state.assistantMessages.last;
    return last.isAssistant ? last : null;
  }

  group('gateway answer', () {
    test('shows the texts and where they came from', () async {
      final message = await ask(
        FakeLlm(
          MidadAnswer(
            calls: [
              midadCall('fetch_tafsir', fixture: 'fetch_tafsir'),
              midadCall(
                'search_fiqh',
                fixture: 'search_all_sections',
                source: QuotationSource.heekmah,
              ),
            ],
          ),
        ),
      );
      // ما فُحصت صلته يُعرض كله لا أول ثلاثة منه.
      expect(message!.quotations.length, greaterThan(4));
      expect(message.report!.searched, {
        MidadSection.tafsir,
        MidadSection.fiqh,
      });
      expect(message.report!.notice, isNull);
      expect(message.report!.isRuling, isTrue);
      expect(message.content, contains('بُحث في: التفسير، الفقه'));
      final identities = message.quotations.map((q) => q.identity);
      expect(identities.toSet().length, identities.length);
    });

    test('says so when the texts were not checked', () async {
      final message = await ask(
        FakeLlm(
          MidadAnswer(
            isReviewed: false,
            calls: [
              midadCall(
                'search_all_sections',
                fixture: 'search_all_sections',
                source: QuotationSource.heekmah,
              ),
            ],
          ),
        ),
      );
      expect(message!.quotations, hasLength(3));
      expect(message.content, contains('midadReportUnreviewed'.tr));
    });

    test('a search without results says where it looked', () async {
      final message = await ask(
        FakeLlm(
          MidadAnswer(
            calls: [
              midadCall(
                'search_quran_text',
                fixture: 'search_quran_text_empty',
              ),
            ],
          ),
        ),
      );
      expect(message!.quotations, isEmpty);
      expect(message.content, contains('بُحث في: القرآن الكريم'));
      expect(message.content, contains('midadReportNothing'.tr));
    });

    test('the app reaches a server the gateway could not', () async {
      final tafsir = FakeMcp({'fetch_tafsir': reply('fetch_tafsir')});
      final message = await ask(
        FakeLlm(
          MidadAnswer(
            calls: [
              midadCall('fetch_tafsir', arguments: {'surah': 2, 'ayah': 255}),
              midadCall('search_narrator', source: QuotationSource.seerah),
            ],
          ),
        ),
        tafsir: tafsir,
      );
      expect(tafsir.calls.single.$2, {'surah': 2, 'ayah': 255});
      expect(message!.quotations, hasLength(1));
      expect(message.report!.unavailable, {MidadSection.narrators});
      // الجلب المباشر لا يحتاج فحص صلة.
      expect(message.report!.notice, isNull);
    });

    test('a search the app had to run itself is marked unchecked', () async {
      final message = await ask(
        FakeLlm(MidadAnswer(calls: [midadCall('search_quran_text')])),
        tafsir: FakeMcp({'search_quran_text': reply('search_quran_text')}),
      );
      expect(message!.report!.notice, SearchNotice.unreviewed);
    });

    test(
      'a tool error is not a missing server when the input is bad',
      () async {
        final message = await ask(
          FakeLlm(
            MidadAnswer(
              calls: [
                midadCall('fetch_tafsir', fixture: 'fetch_tafsir_bad_source'),
              ],
            ),
          ),
        );
        expect(message!.quotations, isEmpty);
        expect(message.report!.unavailable, isEmpty);
      },
    );

    test('refusals are fixed texts and never search', () async {
      for (final refusal in MidadRefusal.values) {
        final tafsir = FakeMcp({'fetch_ayah': reply('fetch_ayah')});
        final message = await ask(
          FakeLlm(MidadAnswer(refusal: refusal)),
          tafsir: tafsir,
        );
        expect(message!.report, isNull);
        expect(tafsir.calls, isEmpty);
      }
    });

    test('a follow-up question knows which ayahs were shown', () async {
      final answer = MidadAnswer(
        calls: [midadCall('search_quran_text', fixture: 'search_quran_text')],
      );
      final quotation = (await ask(FakeLlm(answer)))!.quotations.first;
      final llm = FakeLlm(answer);
      await ask(llm, question: 'ما إعراب الأولى؟');
      expect(llm.questions, ['ما إعراب الأولى؟']);
      final history = llm.histories.single;
      expect(history.map((m) => m['role']), ['user', 'assistant']);
      final shown = history.last['content'] as String;
      expect(shown, contains('${quotation.surah}:${quotation.ayah}'));
      expect(shown, isNot(contains(quotation.text)));
    });

    test('ayahs use the vocalised mushaf text when it is loaded', () async {
      Future<Quotation> shown(String? Function(int, int) ayahText) async {
        final message = await ask(
          FakeLlm(
            MidadAnswer(
              calls: [midadCall('fetch_ayah', fixture: 'fetch_ayah')],
            ),
          ),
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
  });

  group('direct question', () {
    test('the tafsir of an ayah needs no model', () async {
      final llm = FakeLlm(_down);
      final tafsir = FakeMcp({'fetch_tafsir': reply('fetch_tafsir')});
      final message = await ask(
        llm,
        question: 'فسر لي الآية الرابعة من سورة النساء',
        tafsir: tafsir,
      );
      expect(llm.questions, isEmpty);
      final (tool, arguments) = tafsir.calls.single;
      expect(tool, 'fetch_tafsir');
      expect(arguments, {
        'surah': 4,
        'ayah': 4,
        'sources': ['saadi'],
      });
      expect(message!.quotations, hasLength(1));
      expect(message.report!.searched, {MidadSection.tafsir});
      expect(message.report!.notice, isNull);
    });

    test('a named tafsir is used instead of the default', () async {
      final tafsir = FakeMcp({'fetch_tafsir': reply('fetch_tafsir')});
      await ask(
        FakeLlm(_down),
        question: 'تفسير ابن كثير للآية 5 من سورة البقرة',
        tafsir: tafsir,
      );
      expect(tafsir.calls.single.$2['sources'], ['katheer']);
    });

    test('an ayah comes from the mushaf without a connection', () async {
      final message = await ask(
        FakeLlm(_down),
        question: 'اكتب الآية 1 من سورة الإخلاص',
        ayahText: (surah, ayah) => 'نص $surah:$ayah',
      );
      final quotation = message!.quotations.single;
      expect(quotation.text, 'نص 112:1');
      expect(quotation.attribution, 'سورة الإخلاص — آية 1');
      expect(message.content, contains('- القرآن الكريم: 1'));
    });

    test('an ayah the mushaf does not have is fetched', () async {
      final tafsir = FakeMcp({'fetch_ayah': reply('fetch_ayah')});
      final message = await ask(
        FakeLlm(_down),
        question: 'اكتب الآية 1 من سورة الإخلاص',
        tafsir: tafsir,
        ayahText: (_, _) => null,
      );
      expect(tafsir.calls, hasLength(1));
      expect(message!.quotations.first.text, 'قل هو الله أحد');
    });

    test('an ayah number beyond the surah is explained', () async {
      final message = await ask(
        FakeLlm(_down),
        question: 'تفسير الآية 200 من سورة النساء',
      );
      expect(message!.report, isNull);
      expect(message.content, contains('النساء'));
      expect(message.content, contains('176'));
    });
  });

  group('without the gateway', () {
    test('searches the book servers with the question itself', () async {
      final heekmah = FakeMcp({
        'search_all_sections': reply('search_all_sections'),
      });
      final message = await ask(
        FakeLlm(const LlmException(LlmFailure.overloaded)),
        heekmah: heekmah,
      );
      expect(heekmah.calls.single.$2['query'], 'ما مبطلات الصيام؟');
      expect(message!.quotations, isNotEmpty);
      expect(message.report!.notice, SearchNotice.unreviewed);
      expect(message.report!.unavailable, {MidadSection.seerah});
      expect(state.assistantError.value, isEmpty);
    });

    test('a sectarian question is still refused', () async {
      final heekmah = FakeMcp({
        'search_all_sections': reply('search_all_sections'),
      });
      final message = await ask(
        FakeLlm(_down),
        question: 'ما الفرق بين السنة والشيعة؟',
        heekmah: heekmah,
      );
      expect(message!.report, isNull);
      expect(heekmah.calls, isEmpty);
    });

    test('limits are explained, not worked around', () async {
      for (final failure in [LlmFailure.rateLimited, LlmFailure.tooLarge]) {
        final heekmah = FakeMcp({
          'search_all_sections': reply('search_all_sections'),
        });
        final message = await ask(
          FakeLlm(LlmException(failure)),
          heekmah: heekmah,
        );
        expect(message, isNull);
        expect(state.assistantError.value, failure.messageKey.tr);
        expect(heekmah.calls, isEmpty);
      }
    });

    test('searches the books on the device when all servers fail', () async {
      final asked = <String>[];
      final message = await ask(
        FakeLlm(_down),
        searchDevice: (question) async {
          asked.add(question);
          return (
            searched: {MidadSection.fiqh},
            quotations: [
              const Quotation(
                text: 'نص',
                type: QuotationType.fiqh,
                bookSourceName: 'المغني',
              ),
            ],
          );
        },
      );
      expect(asked, ['ما مبطلات الصيام؟']);
      expect(message!.quotations.single.text, 'نص');
      expect(message.report!.searched, {MidadSection.fiqh});
      expect(message.report!.unavailable, isEmpty);
      expect(message.content, contains('midadReportOnDevice'.tr));
    });

    test(
      'a connection error is shown when there is nothing to search',
      () async {
        final message = await ask(
          FakeLlm(_down),
          searchDevice: (_) async => null,
        );
        expect(message, isNull);
        expect(state.assistantError.value, 'assistantMcpError'.tr);
      },
    );
  });

  test('a closed conversation receives nothing', () async {
    state.addAssistantUserMessage('سؤال');
    final heekmah = FakeMcp({
      'search_all_sections': reply('search_all_sections'),
    });
    await UnifiedOrchestrator(
      llm: FakeLlm(_down),
      tafsir: FakeMcp({}),
      heekmah: heekmah,
      seerah: FakeMcp({}),
    ).handleUserMessage(userText: 'سؤال', state: state, isCurrent: () => false);
    expect(heekmah.calls, isEmpty);
    expect(state.assistantMessages, hasLength(1));
    expect(state.assistantError.value, isEmpty);
  });

  test('the next part is asked for with the same source', () async {
    final first = midadExtract('fetch_tafsir').single;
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
}
