"""التجريد يطابق خادم البحث حرفيًا. الملف نفسه يختبر نسخة Dart في التطبيق."""
import json
import pathlib

from stem import expand_term, is_contents, is_footnotes, query_terms, search_tokens

CASES = json.loads((pathlib.Path(__file__).parent / 'data/stem_cases.json').read_text('utf8'))


def test_tokens_match_the_server():
    wrong = [(t, search_tokens(t), want) for t, want in CASES['tokens'] if search_tokens(t) != want]
    assert not wrong, wrong[:3]


def test_query_terms_match_the_server():
    wrong = [(q, query_terms(q), want) for q, want, _ in CASES['queries'] if query_terms(q) != want]
    assert not wrong, wrong[:3]


def test_synonyms_match_the_server():
    for _, terms, want in CASES['queries']:
        assert [expand_term(t) for t in terms] == want


def test_footnotes_and_contents_match_the_server():
    for text, footnotes, contents in CASES['kinds']:
        assert (is_footnotes(text), is_contents(text)) == (footnotes, contents), text[:80]


def test_empty_text_has_no_tokens():
    assert search_tokens('') == []
    assert query_terms('؟') == []
