import re

from chunking import CAP, chunk_book, letters


def row(i, text, page=1):
    return {'id': i, 'text': text, 'page': str(page)}


def squash(text):
    return re.sub(r'\s+', '', text)


SENTENCE = 'هذه جملة من كلام المؤلف رحمه الله في بيان المسألة وأدلتها.'


def test_sentence_split_across_rows_stays_whole():
    rows = [row(1, 'قال المؤلف إن الوضوء شرط'), row(2, 'لصحة الصلاة. ' + SENTENCE * 1)]
    chunks = chunk_book(rows, {})
    assert 'الوضوء شرط لصحة الصلاة.' in chunks[0]['text']


def test_no_text_is_lost_or_repeated():
    rows = [row(i, ' '.join([SENTENCE] * (i % 7 + 1)) + ' وبقية', i) for i in range(1, 60)]
    chunks = chunk_book(rows, {5: [('هذه جملة', 'هذه جملة')], 20: [('لا وجود له في النص', 'لا وجود له في النص')]})
    assert squash(' '.join(c['text'] for c in chunks)) == squash(' '.join(r['text'] for r in rows))


def test_chunks_end_at_sentences_and_respect_the_cap():
    rows = [row(i, ' '.join([SENTENCE] * 8)) for i in range(1, 20)]
    chunks = chunk_book(rows, {})
    assert len(chunks) > 5
    for c in chunks:
        assert c['text'].endswith('.')
        assert letters(c['text']) <= CAP


def test_long_text_without_full_stops_is_still_capped():
    chunks = chunk_book([row(1, 'كلمة ' * 900)], {})
    assert all(letters(c['text']) <= CAP for c in chunks)


def test_new_chapter_starts_at_its_heading_not_at_its_row():
    before = ' '.join([SENTENCE] * 3)
    after = ' '.join([SENTENCE] * 3)
    rows = [row(1, before), row(2, f'{before} [باب الوُضوءِ] {after}')]
    chunks = chunk_book(rows, {2: [('باب الوضوء', 'باب الوضوء')]})
    chapter = [c for c in chunks if c['title'] == 'باب الوضوء']
    assert chapter[0]['text'].startswith('[باب الوُضوءِ]')
    assert all(c['title'] == '' for c in chunks if c not in chapter)


def test_joined_titles_use_the_first_heading_position():
    body = ' '.join([SENTENCE] * 4)
    rows = [row(1, f'{body} [متى تجب] ولا تجب إلا بأمرين. {body} [حكمتها] {body}')]
    chunks = chunk_book(rows, {1: [('متى تجب، حكمتها', 'متى تجب، حكمتها')]})
    assert next(c for c in chunks if c['title'])['text'].startswith('[متى تجب]')


def test_heading_alone_joins_the_text_after_it():
    body = ' '.join([SENTENCE] * 4)
    rows = [row(1, body), row(2, '[كتاب الشهادات]'), row(3, f'[باب شروطها] {body}')]
    chunks = chunk_book(rows, {2: [('كتاب الشهادات', 'كتاب الشهادات')], 3: [('باب شروطها', 'باب شروطها')]})
    assert min(letters(c['text']) for c in chunks) >= 60
    assert chunks[-1]['text'].startswith('[كتاب الشهادات] [باب شروطها]')
    assert chunks[-1]['title'] == 'باب شروطها'


def test_short_tail_joins_the_chunk_before_it():
    rows = [row(1, ' '.join([SENTENCE] * 11) + ' والله أعلم.')]
    chunks = chunk_book(rows, {})
    assert chunks[-1]['text'].endswith('والله أعلم.')
    assert min(letters(c['text']) for c in chunks) >= 60


def test_page_is_where_the_chunk_starts():
    body = ' '.join([SENTENCE] * 12)
    chunks = chunk_book([row(1, body, 7), row(2, body, 8)], {})
    assert chunks[0]['page'] == '7'
    assert chunks[-1]['page'] == '8'


def test_book_without_rows():
    assert chunk_book([], {}) == []


def test_several_chapters_on_one_page_are_found_in_order():
    body = ' '.join([SENTENCE] * 4)
    rows = [row(1, f'{body}\nفصل: في الأول. {body}\nفصل: في الثاني. {body}')]
    chunks = chunk_book(rows, {1: [('فصل في الأول', 'كتاب ‹ فصل في الأول'), ('فصل في الثاني', 'كتاب ‹ فصل في الثاني')]})
    assert [(c['title'], c['text'][:13]) for c in chunks[1:]] == [
        ('كتاب ‹ فصل في الأول', 'فصل: في الأول'), ('كتاب ‹ فصل في الثاني', 'فصل: في الثاني'[:13])]


def test_title_not_in_the_text_starts_at_the_first_new_paragraph():
    body = ' '.join([SENTENCE] * 4)
    rows = [row(1, 'بداية جملة'), row(2, f'تتمة الجملة. {body}\n{body}')]
    chunks = chunk_book(rows, {2: [('عنوان من وضع المحقق', 'عنوان من وضع المحقق')]})
    assert [c['title'] for c in chunks] == ['', 'عنوان من وضع المحقق']
    assert chunks[0]['text'].startswith('بداية جملة تتمة الجملة.')


def test_paragraph_end_is_a_place_to_cut():
    line = 'سطر من الكلام لا نقطة في آخره وفيه كلمات كثيرة جدا'
    chunks = chunk_book([row(1, '\n'.join([line] * 40))], {})
    assert all(c['text'].endswith('جدا') and c['text'].startswith('سطر') for c in chunks)


def test_verse_reference_stays_with_its_verse():
    verse = 'وقوله تعالى: {وعد الله الذين آمنوا منكم وعملوا الصالحات} [النور: ٥٥] وما بعدها'
    chunks = chunk_book([row(1, ' '.join([verse] * 40))], {})
    assert len(chunks) > 1
    assert not any(c['text'].startswith('[النور') for c in chunks)
