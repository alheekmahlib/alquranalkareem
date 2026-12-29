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
      List<Object> Function()? tools,
    }) => FakeHttpAdapter((request) async {
      final body = _body(request);
      return switch (body['method']) {
        'initialize' => jsonReply(
          {'jsonrpc': '2.0', 'id': body['id'], 'result': <String, Object>{}},
          headers: {'mcp-session-id': 'session-1'},
        ),
        'tools/list' => jsonReply({
          'jsonrpc': '2.0',
          'id': body['id'],
          'result': {
            'tools':
                tools?.call() ??
                [
                  {'name': 'fetch_ayah'},
                ],
          },
        }),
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
      var tools = <Object>[];
      final mcp = client(
        server(
          (r) async => jsonReply(toolReply(r['id'], 'نص')),
          tools: () => tools,
        ),
      );
      await expectLater(mcp.ensureInitialized(), throwsA(isA<McpException>()));
      tools = [
        {'name': 'fetch_ayah'},
      ];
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
    const messages = [
      {'role': 'user', 'content': 'سؤال'},
    ];
    final answer = {
      'choices': [
        {
          'message': {'content': 'fiqh'},
        },
      ],
    };

    Future<(LlmResponse?, LlmFailure?, FakeHttpAdapter)> run(
      Future<ResponseBody> Function(int attempt) reply, {
      List<Map<String, dynamic>> tools = const [],
    }) async {
      var attempt = 0;
      final adapter = FakeHttpAdapter((_) => reply(++attempt));
      final llm = LlmService(url: 'https://llm.test', dio: fakeDio(adapter));
      try {
        final response = await llm.chatCompletion(
          messages: messages,
          tools: tools,
          forceToolUse: true,
        );
        return (response, null, adapter);
      } on LlmException catch (e) {
        return (null, e.failure, adapter);
      }
    }

    test('lets the gateway choose the model', () async {
      final (response, _, adapter) = await run(
        (_) async => jsonReply(answer),
        tools: [const McpTool(name: 'fetch_ayah').toOpenAiFunction()],
      );
      expect(response!.content, 'fiqh');
      final body = _body(adapter.requests.single);
      expect(body['provider'], 'auto');
      expect(body['mode'], 'answer');
      expect(body['tool_choice'], 'required');
    });

    test('retries once when the gateway cannot be reached', () async {
      final (response, _, adapter) = await run(
        (attempt) async => attempt == 1
            ? throw DioException.connectionError(
                requestOptions: RequestOptions(),
                reason: 'reset',
              )
            : jsonReply(answer),
      );
      expect(response, isNotNull);
      expect(adapter.requests, hasLength(2));

      final (_, failure, failing) = await run(
        (_) async => jsonReply('', status: 520),
      );
      expect(failure, LlmFailure.unreachable);
      expect(failing.requests, hasLength(2));
    });

    test('never retries a spent quota or an exhausted model chain', () async {
      for (final (status, expected) in [
        (429, LlmFailure.rateLimited),
        (502, LlmFailure.overloaded),
        (413, LlmFailure.tooLarge),
        (400, LlmFailure.unexpected),
      ]) {
        final (_, failure, adapter) = await run(
          (_) async => jsonReply({'error': 'x'}, status: status),
        );
        expect(failure, expected);
        expect(adapter.requests, hasLength(1), reason: '$status');
      }
    });
  });
}
