import 'dart:convert';
import 'dart:io';

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/midad/support.dart';

/// حالات مشتركة مع سكربت البناء: لو اختلف حرف بين الجهتين ساء البحث بلا رسالة.
const _cases = 'tools/midad_index/tests/data';

dynamic _json(String name) =>
    jsonDecode(File('$_cases/$name').readAsStringSync());

void main() {
  group('ArabicStemmer matches the index builder', () {
    final cases = _json('stem_cases.json') as Map<String, dynamic>;

    test('words of a passage', () {
      for (final [text as String, tokens as List] in cases['tokens'] as List) {
        expect(ArabicStemmer.tokens(text), tokens, reason: text);
      }
    });

    test('important words of a question', () {
      for (final [question as String, terms as List, forms as List]
          in cases['queries'] as List) {
        final found = ArabicStemmer.queryTerms(question);
        expect(found, terms, reason: question);
        expect(found.map(ArabicStemmer.expand), forms, reason: question);
      }
    });

    test('text without words gives none', () {
      expect(ArabicStemmer.tokens(''), isEmpty);
      expect(ArabicStemmer.queryTerms('؟'), isEmpty);
    });
  });

  group('SearchTokenizer', () {
    final tokenizer = SearchTokenizer.fromJson(midadTokenizerJson());

    test('gives the ids of the original tokenizer', () {
      for (final [text as String, ids as List]
          in _json('tokenizer_cases.json') as List) {
        expect(tokenizer.encode(text), ids, reason: jsonEncode(text));
      }
    });

    test('a long question is cut but keeps its closing mark', () {
      final ids = tokenizer.encode('ما حكم الصيام ' * 80, limit: 64);
      expect(ids, hasLength(64));
      expect((ids.first, ids.last), (2, 3));
    });

    test('a damaged file is refused', () {
      expect(
        () => SearchTokenizer.fromJson({'vocab': <String>[]}),
        throwsFormatException,
      );
    });
  });
}
