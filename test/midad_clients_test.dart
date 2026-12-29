import 'dart:convert';

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/midad/support.dart';

Map<String, dynamic> _body(RequestOptions request) =>
    jsonDecode(request.data as String) as Map<String, dynamic>;

void main() {
  group('McpClient', () {
    /// خادم سليم؛ [onCall] يجيب `tools/call`.
    FakeHttpAdapter server(
      Future<ResponseBody> Function(Map<String, dynamic> request) onCall, {
      bool Function()? isStarting,
    }) => FakeHttpAdapter((request) async {
      final body = _body(request);
      return switch (body['method']) {
        'initialize' when isStarting?.call() ?? false => jsonReply(
          '',
          status: 503,
        ),
        'initialize' => jsonReply(
          {'jsonrpc': '2.0', 'id': body['id'], 'result': <String, Object>{}},
          headers: {'mcp-session-id': 'session-1'},
        ),
        'tools/call' => await onCall(body),
        _ => jsonReply('', status: 202),
      };
    });

    McpClient client(FakeHttpAdapter adapter) => McpClient(
      name: 'test',
      endpoint: 'https://mcp.test/mcp',
      dio: fakeDio(adapter),
    );

    Map<String, dynamic> toolReply(Object? id, String text) => {
      'jsonrpc': '2.0',
      'id': id,
      'result': {
        'content': [
          {'type': 'text', 'text': text},
        ],
      },
    };

    test('parallel first calls share one handshake', () async {
      final adapter = server((r) async => jsonReply(toolReply(r['id'], 'نص')));
      final mcp = client(adapter);
      final results = await Future.wait([
        mcp.callTool('fetch_ayah', {'surah': 1, 'ayah': 1}),
        mcp.callTool('fetch_ayah', {'surah': 1, 'ayah': 2}),
      ]);
      expect(results.map((r) => r.text), ['نص', 'نص']);
      expect(
        adapter.requests.where((r) => _body(r)['method'] == 'initialize'),
        hasLength(1),
      );
      expect(adapter.requests.last.headers['Mcp-Session-Id'], 'session-1');
    });

    test('a failed start is retried on the next call', () async {
      var isStarting = true;
      final mcp = client(
        server(
          (r) async => jsonReply(toolReply(r['id'], 'نص')),
          isStarting: () => isStarting,
        ),
      );
      await expectLater(mcp.ensureInitialized(), throwsA(isA<McpException>()));
      isStarting = false;
      expect((await mcp.callTool('fetch_ayah', {})).text, 'نص');
    });

    test('an expired session is renewed once', () async {
      var expired = true;
      final adapter = server((r) async {
        if (!expired) return jsonReply(toolReply(r['id'], 'نص'));
        expired = false;
        return jsonReply('', status: 404);
      });
      expect((await client(adapter).callTool('fetch_ayah', {})).text, 'نص');
      expect(
        adapter.requests.where((r) => _body(r)['method'] == 'initialize'),
        hasLength(2),
      );
    });

    test('the reply is picked by id among streamed events', () async {
      final adapter = server((r) async {
        const notice = {'jsonrpc': '2.0', 'method': 'notifications/progress'};
        return jsonReply(
          'event: message\r\ndata: ${jsonEncode(notice)}\r\n\r\n'
          'event: message\r\ndata: ${jsonEncode(toolReply(r['id'], 'نص'))}'
          '\r\n\r\n',
        );
      });
      expect((await client(adapter).callTool('fetch_ayah', {})).text, 'نص');
    });

    test('protocol, HTTP and network errors all throw McpException', () async {
      final replies = <Future<ResponseBody> Function(Map<String, dynamic>)>[
        (r) async => jsonReply({
          'jsonrpc': '2.0',
          'id': r['id'],
          'error': {'code': -32602, 'message': 'bad'},
        }),
        (r) async => jsonReply('oops', status: 500),
        (r) async => jsonReply('<html>'),
        (r) async => throw DioException.connectionError(
          requestOptions: RequestOptions(),
          reason: 'offline',
        ),
      ];
      for (final reply in replies) {
        await expectLater(
          client(server(reply)).callTool('fetch_ayah', {}),
          throwsA(isA<McpException>()),
        );
      }
    });

    test('a server without an endpoint fails without a request', () async {
      final adapter = server((r) async => jsonReply(''));
      final mcp = McpClient(name: 'x', endpoint: '', dio: fakeDio(adapter));
      expect(mcp.isConfigured, isFalse);
      await expectLater(mcp.ensureInitialized(), throwsA(isA<McpException>()));
      expect(adapter.requests, isEmpty);
    });

    test('a tool failure is a result, not an exception', () {
      expect(midadResult('fetch_tafsir_bad_source').isError, isTrue);
    });
  });

  group('LlmService', () {
    const reply = {
      'reviewed': true,
      'calls': [
        {
          'source': 'tafsir',
          'tool': 'fetch_ayah',
          'arguments': {'surah': 1, 'ayah': 1},
          'result': {
            'content': [
              {'type': 'text', 'text': '{}'},
            ],
          },
        },
        {'source': 'seerah', 'tool': 'search_seerah', 'error': 'unreachable'},
        {'source': 'futureServer', 'tool': 'x'},
      ],
    };

    LlmService service(FakeHttpAdapter adapter) => LlmService(
      url: 'https://llm.test/v1/midad/chat',
      dio: fakeDio(adapter),
    );

    Future<(MidadAnswer?, LlmFailure?, FakeHttpAdapter)> ask(
      Future<ResponseBody> Function(int attempt) reply,
    ) async {
      var attempt = 0;
      final adapter = FakeHttpAdapter((_) => reply(++attempt));
      try {
        final answer = await service(adapter).ask(
          'سؤال',
          history: const [
            {'role': 'user', 'content': 'سابق'},
          ],
        );
        return (answer, null, adapter);
      } on LlmException catch (e) {
        return (null, e.failure, adapter);
      }
    }

    test('asks next to the configured URL and reads the calls', () async {
      final (answer, _, adapter) = await ask((_) async => jsonReply(reply));
      final request = adapter.requests.single;
      expect(request.uri.path, '/v1/midad/ask');
      expect(_body(request).keys, ['question', 'history']);
      expect(answer!.isReviewed, isTrue);
      expect(answer.refusal, isNull);
      expect(answer.calls.map((c) => c.tool), ['fetch_ayah', 'search_seerah']);
      expect(answer.calls.first.result!.text, '{}');
      expect(answer.calls.last.result, isNull);
    });

    test('reads a refusal', () async {
      final (answer, _, _) = await ask(
        (_) async => jsonReply({
          'refused': 'off_topic',
          'reviewed': true,
          'calls': <Object>[],
        }),
      );
      expect(answer!.refusal, MidadRefusal.offTopic);
    });

    test('retries once when the gateway cannot be reached', () async {
      final (answer, _, adapter) = await ask(
        (attempt) async => attempt == 1
            ? throw DioException.connectionError(
                requestOptions: RequestOptions(),
                reason: 'reset',
              )
            : jsonReply(reply),
      );
      expect(answer, isNotNull);
      expect(adapter.requests, hasLength(2));

      final (_, failure, failing) = await ask(
        (_) async => jsonReply('', status: 520),
      );
      expect(failure, LlmFailure.unreachable);
      expect(failing.requests, hasLength(2));
    });

    test('never repeats a request the gateway has answered', () async {
      for (final (status, expected) in [
        (429, LlmFailure.rateLimited),
        (502, LlmFailure.overloaded),
        (413, LlmFailure.tooLarge),
        (404, LlmFailure.unexpected),
        (200, LlmFailure.unexpected),
      ]) {
        final (_, failure, adapter) = await ask(
          (_) async => jsonReply({'error': 'x'}, status: status),
        );
        expect(failure, expected);
        expect(adapter.requests, hasLength(1), reason: '$status');
      }
    });

    test('a rating carries the question only when it is given', () async {
      final adapter = FakeHttpAdapter((_) async => jsonReply({'saved': true}));
      final llm = service(adapter);
      await llm.sendFeedback(isHelpful: true, tools: ['fetch_ayah']);
      await llm.sendFeedback(isHelpful: false, question: 'سؤال');
      expect(adapter.requests.first.uri.path, '/v1/midad/feedback');
      expect(_body(adapter.requests.first), {
        'helpful': true,
        'tools': ['fetch_ayah'],
      });
      expect(_body(adapter.requests.last), {
        'helpful': false,
        'tools': <String>[],
        'question': 'سؤال',
        'consent': true,
      });
    });

    test('fails clearly when the gateway URL is not configured', () {
      expect(
        LlmService(url: '').ask('سؤال'),
        throwsA(
          isA<LlmException>().having(
            (e) => e.failure,
            'failure',
            LlmFailure.notConfigured,
          ),
        ),
      );
    });
  });
}
