import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter_test/flutter_test.dart';

/// يستهلك من حصة البوابة الحية، فلا يعمل إلا بـ
/// `--dart-define=MIDAD_LIVE_TEST=true --dart-define-from-file=.midad.local.json`.
void main() {
  const enabled = bool.fromEnvironment('MIDAD_LIVE_TEST');
  const timeout = Timeout(Duration(minutes: 3));

  Future<AiSearchState> ask(String question) async {
    final state = AiSearchState()..addAssistantUserMessage(question);
    addTearDown(state.searchTextEditing.dispose);
    await UnifiedOrchestrator().handleUserMessage(
      userText: question,
      state: state,
    );
    expect(state.assistantError.value, isEmpty);
    return state;
  }

  test(
    'live gateway finds checked texts for a question',
    () async {
      final reply = (await ask('ما مبطلات الصيام؟')).assistantMessages.last;
      expect(reply.report!.searched, contains(MidadSection.fiqh));
      expect(reply.report!.notice, isNull);
      expect(reply.quotations, isNotEmpty);
    },
    skip: !enabled,
    timeout: timeout,
  );

  test(
    'live gateway refuses an unrelated question',
    () async {
      final reply = (await ask('اكتب لي برنامجاً بلغة بايثون'));
      expect(reply.assistantMessages.last.report, isNull);
    },
    skip: !enabled,
    timeout: timeout,
  );
}
