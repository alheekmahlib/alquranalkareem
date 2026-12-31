part of '../ai_search.dart';

/// يحوّل السؤال إلى رموز نموذج البحث (BPE).
///
/// يقرأ `tokenizer.json` المصغّر الذي يبنيه `tools/midad_index/build_model.py`،
/// ويجب أن يعطي رموز المحلل الأصلي نفسها: `tests/data/tokenizer_cases.json`.
class SearchTokenizer {
  SearchTokenizer._(
    this._ids,
    this._merges,
    this._replacements,
    this._compatible,
  );

  /// يرمي [FormatException] إن كان الملف ناقصًا أو تالفًا.
  factory SearchTokenizer.fromJson(Map<String, dynamic> json) {
    try {
      final vocab = (json['vocab'] as List).cast<String>();
      final ids = {for (final (i, token) in vocab.indexed) token: i};
      final merges = <int, (int, int)>{};
      for (final (rank, pair) in (json['merges'] as List).indexed) {
        final [left as int, right as int] = pair as List;
        merges[_pair(left, right)] = (rank, ids[vocab[left] + vocab[right]]!);
      }
      return SearchTokenizer._(
        ids,
        merges,
        (json['sub'] as Map).cast<String, String>(),
        (json['nfkc'] as Map).cast<String, String>(),
      );
    } on Object catch (e) {
      throw FormatException('Damaged tokenizer file: $e');
    }
  }

  static const _open = 2;
  static const _close = 3;

  static final _invisible = RegExp(
    '[\u00ad\u061c\u200b-\u200f\u202a-\u202e\u2060-\u2064\u2066-\u2069\ufeff\u0640]',
  );
  static final _marks = RegExp('[\u064b-\u0652\u0670]');
  static final _alef = RegExp('[آأإٱ]');
  static final _newLine = RegExp('\r\n?|[\u000b\u000c\u0085\u2028\u2029]');
  static final _space = RegExp(
    '[\t\u00a0\u1680\u2000-\u200a\u202f\u205f\u3000 ]+',
  );
  static final _newLines = RegExp(r' ?\n[\n ]*');
  static final _word = RegExp('▁?[^▁]+|▁');
  static final _piece = RegExp(
    r'\n+|▁?\p{N}|▁?[^\p{L}\p{M}\p{N}\s▁]+',
    unicode: true,
  );

  final Map<String, int> _ids;

  /// زوج متجاور ← (أولويته، الرمز الناتج).
  final Map<int, (int, int)> _merges;
  final Map<String, String> _replacements;
  final Map<String, String> _compatible;

  static int _pair(int left, int right) => left * 65536 + right;

  /// رموز [text] بين رمزي البداية والنهاية، و[limit] يشملهما.
  List<int> encode(String text, {int limit = 1024}) {
    final clean = _normalize(text);
    final ids = <int>[];
    if (clean.isNotEmpty) {
      final joined = '▁${clean.replaceAll(' ', '▁')}';
      for (final word in _word.allMatches(joined)) {
        _encodeWord(word[0]!, ids);
      }
    }
    return [_open, ...ids.take(limit - 2), _close];
  }

  void _encodeWord(String word, List<int> out) {
    var at = 0;
    for (final match in _piece.allMatches(word)) {
      if (match.start > at) _merge(word.substring(at, match.start), out);
      _merge(match[0]!, out);
      at = match.end;
    }
    if (at < word.length) _merge(word.substring(at), out);
  }

  /// يدمج أولى الأزواج بالأولوية حتى لا يبقى زوج معروف.
  void _merge(String piece, List<int> out) {
    final ids = <int>[
      for (final rune in piece.runes) ..._character(String.fromCharCode(rune)),
    ];
    while (ids.length > 1) {
      (int, int)? best;
      var at = -1;
      for (var i = 0; i < ids.length - 1; i++) {
        final found = _merges[_pair(ids[i], ids[i + 1])];
        if (found != null && (best == null || found.$1 < best.$1)) {
          best = found;
          at = i;
        }
      }
      if (best == null) break;
      ids[at] = best.$2;
      ids.removeAt(at + 1);
    }
    out.addAll(ids);
  }

  /// الحرف المجهول يُكتب بايتات.
  Iterable<int> _character(String character) {
    final id = _ids[character];
    if (id != null) return [id];
    return utf8
        .encode(character)
        .map(
          (byte) =>
              _ids['<0x${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}>']!,
        );
  }

  String _normalize(String text) {
    final plain = _mapEach(
      text.replaceAll('▁', ' '),
      _compatible,
    ).replaceAll(_invisible, '').replaceAll(_marks, '').replaceAll(_alef, 'ا');
    return _mapEach(plain, _replacements)
        .replaceAll(_newLine, '\n')
        .replaceAll(_space, ' ')
        .replaceAll(_newLines, '\n ')
        .trim();
  }

  static String _mapEach(String text, Map<String, String> map) =>
      text.runes.map(String.fromCharCode).map((c) => map[c] ?? c).join();
}
