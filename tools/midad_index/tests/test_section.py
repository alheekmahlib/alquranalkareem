import sqlite3

import numpy as np
import pytest

from section import Section, agree, build, fuse, open_section

RNG = np.random.default_rng(1)


def unit(rows):
    rows = np.asarray(rows, np.float32)
    return rows / np.linalg.norm(rows, axis=1, keepdims=True)


def passage(text, title='', **extra):
    return {'book': 'كتاب المثال', 'author': 'المؤلف', 'text': text, 'title': title, 'page': '3', 'matn': 0, 'origin': None, **extra}


PASSAGES = [
    passage('حَدَّثَنَا فلانٌ: مَن صامَ يومَ عرفةَ', 'باب الصوم', matn=15, origin=1),
    passage('تجب الزكاة في الذهب إذا بلغ النصاب'),
    passage('غزوة بدر كانت في رمضان'),
    passage('آداب الجلوس في الطريق'),
]
VECTORS = unit(RNG.normal(size=(len(PASSAGES), 256)))


@pytest.fixture
def path(tmp_path):
    return build(tmp_path / 'demo.sqlite', 'demo', PASSAGES, VECTORS, model='abc')


def test_text_is_stored_verbatim_with_its_place(path):
    found = Section(open_section(path)).passage(1)
    assert found['body'] == PASSAGES[0]['text']
    assert (found['book'], found['author'], found['title'], found['reference'], found['matn']) == ('كتاب المثال', 'المؤلف', 'باب الصوم', '3', 15)
    assert 'إسلام ويب' in found['origin']


def test_nearest_vector_comes_first(path):
    found = Section(open_section(path)).search('لا كلمة مشتركة هنا', VECTORS[3])
    assert found[0][0] == 4
    assert found[0][1] == pytest.approx(1, abs=0.01)


def test_words_find_a_passage_by_its_synonym(path):
    assert Section(open_section(path)).words('الصيام')[0] == 1


def test_isnad_is_not_searched_as_words(path):
    assert Section(open_section(path)).words('فلان') == []


def test_an_ayah_is_shown_as_in_the_mushaf_and_searched_as_typed(tmp_path):
    ayah = passage('ٱلۡحَمۡدُ لِلَّهِ رَبِّ ٱلۡعَٰلَمِينَ', search='الحمد لله رب العالمين')
    section = Section(open_section(build(tmp_path / 'q.sqlite', 'q', [ayah], VECTORS[:1], model='abc')))
    assert section.words('رب العالمين') == [1]
    assert section.passage(1)['body'] == ayah['text']


def test_question_without_words_still_works(path):
    assert Section(open_section(path)).words('؟؟') == []
    assert len(Section(open_section(path)).search('؟؟', VECTORS[0])) == 4


def test_meaning_is_the_exact_nearest_list(tmp_path):
    # أكثر من صف متجهات واحد، وبلا بنية تُسهّل البحث: أي ترشيح تقريبي يسقط هنا.
    vectors = unit(RNG.normal(size=(9000, 256)))
    path = build(tmp_path / 'big.sqlite', 'big', [passage('نص')] * 9000, vectors, model='abc')
    section = Section(open_section(path))
    query = unit(RNG.normal(size=(1, 256)))[0]
    stored = np.round(vectors / np.abs(vectors).max(axis=1, keepdims=True) * 127)
    near = stored @ query / np.linalg.norm(stored, axis=1)
    found = section.meaning(query)
    assert [i for i, _ in found] == [int(i) + 1 for i in np.argsort(-near)[:50]]
    assert np.allclose([score for _, score in found], np.sort(near)[::-1][:50], atol=1e-5)


def test_file_is_read_only(path):
    with pytest.raises(sqlite3.OperationalError):
        open_section(path).execute('DELETE FROM passages')


def test_wrong_vector_count_is_refused(tmp_path):
    with pytest.raises(ValueError):
        build(tmp_path / 'x.sqlite', 'x', PASSAGES, VECTORS[:2], model='abc')


def test_fusion_prefers_meaning_and_rewards_agreement():
    assert fuse([1, 2, 3], [3, 9])[0] == 3
    assert fuse([1, 2], [8, 9])[0] == 1
    assert fuse([], [8, 9]) == [8, 9]


def test_both_variant_is_the_middle_of_the_two(tmp_path):
    from embed import load_vectors

    np.save(tmp_path / 'demo.text.npy', np.array([[1, 0]], np.float16))
    np.save(tmp_path / 'demo.title.npy', np.array([[0, 1]], np.float16))
    assert load_vectors('demo', 'text', tmp_path).tolist() == [[1, 0]]
    assert np.allclose(load_vectors('demo', 'both', tmp_path), [[0.7071, 0.7071]], atol=1e-3)


def test_an_ayah_found_in_several_tafsirs_rises():
    # 1 و2 من تفسيرين للآية نفسها، و3 وحده عن آية أخرى وأقرب منهما قليلًا.
    places = {3: ('7:77', 6), 1: ('27:18', 2), 2: ('27:17-19', 3)}
    assert agree({3: 0.18, 1: 0.17, 2: 0.16}, places) == [1, 3, 2]


def test_two_texts_of_one_tafsir_do_not_support_each_other():
    places = {3: ('7:77', 6), 1: ('27:18', 2), 2: ('27:18', 2)}
    assert agree({3: 0.18, 1: 0.17, 2: 0.16}, places) == [3, 1, 2]


def test_the_first_texts_are_about_different_ayahs_and_none_is_lost():
    places = {i: ('2:255', i) for i in range(1, 5)} | {i: (f'3:{i}', 1) for i in range(5, 11)}
    scores = {i: 1 / i for i in places}
    # خمس آيات مختلفة، ثم الباقي كله بترتيبه.
    assert agree(scores, places) == [1, 5, 6, 7, 8, 2, 3, 4, 9, 10]


def test_only_the_tafsir_section_is_ranked_by_ayah(tmp_path):
    texts = [passage('نص', book=f'تفسير {i}', page=ayah) for i, ayah in enumerate(('1:1', '1:1', '1:2', '1:3'))]
    order = {}
    for name in ('quran_tafsir', 'fiqh'):
        path = build(tmp_path / f'{name}.sqlite', name, texts, unit([[1, i / 10] + [0] * 254 for i in range(4)]), model='abc')
        order[name] = [i for i, _ in Section(open_section(path)).search('؟؟', unit([[1] + [0] * 255])[0])]
    assert order == {'quran_tafsir': [1, 3, 4, 2], 'fiqh': [1, 2, 3, 4]}
