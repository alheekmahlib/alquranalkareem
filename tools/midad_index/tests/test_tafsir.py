from tafsir import AYAH_BOOK, ayah_passages, plain_html, tafsir_passages

AYAHS = {
    (27, 17): {'surah': 'النمل', 'text': 'وَحُشِرَ', 'plain': 'وحشر لسليمان جنوده'},
    (27, 18): {'surah': 'النمل', 'text': 'حَتَّىٰ', 'plain': 'قالت نملة يا أيها النمل ادخلوا مساكنكم'},
    (27, 19): {'surah': 'النمل', 'text': 'فَتَبَسَّمَ', 'plain': 'فتبسم ضاحكا من قولها'},
}
LONG = 'هذا تفسير طويل بما يكفي ليكون نصا مستقلا يبحث فيه السائل عن معنى الآية.'


def build(texts):
    return tafsir_passages('تفسير', 'المؤلف', texts, AYAHS)


def test_each_text_carries_its_ayah():
    [p] = build({(27, 18): LONG})
    assert p['title'] == 'سورة النمل ‹ الآية 18'
    assert p['page'] == '27:18'
    assert p['context'] == 'سورة النمل. قالت نملة يا أيها النمل ادخلوا مساكنكم'
    assert (p['book'], p['author'], p['text'], p['matn']) == ('تفسير', 'المؤلف', LONG, 0)


def test_a_text_shared_by_ayahs_appears_once():
    [p] = build({(27, 17): LONG, (27, 18): LONG, (27, 19): LONG})
    assert p['title'] == 'سورة النمل ‹ الآيات 17–19'
    assert p['page'] == '27:17-19'
    assert 'لسليمان' in p['context'] and 'فتبسم' in p['context']


def test_the_same_words_elsewhere_are_kept():
    found = build({(27, 17): LONG, (27, 18): LONG + ' وزيادة.', (27, 19): LONG})
    assert [p['page'] for p in found] == ['27:17', '27:18', '27:19']


def test_no_text_is_lost_or_repeated():
    text = ' '.join(f'الجملة رقم {i} في تفسير الآية.' for i in range(200))
    found = build({(27, 18): text})
    assert len(found) > 1 and ' '.join(p['text'] for p in found) == text
    assert {p['page'] for p in found} == {'27:18'}


def test_a_word_or_two_is_not_a_result():
    assert build({(27, 18): 'تقدم تفسير هذه الآية'}) == []


def test_long_ayahs_do_not_crowd_out_the_tafsir():
    ayahs = {(2, 282): {'surah': 'البقرة', 'text': '', 'plain': ' '.join(['كلمة'] * 100)}}
    [p] = tafsir_passages('تفسير', '', {(2, 282): LONG}, ayahs)
    assert len(p['context'].split()) == 32


def test_ayahs_are_shown_as_in_the_mushaf_and_searched_as_typed():
    first = ayah_passages(AYAHS)[1]
    assert first['book'] == AYAH_BOOK
    assert (first['text'], first['search'], first['page']) == ('حَتَّىٰ', 'قالت نملة يا أيها النمل ادخلوا مساكنكم', '27:18')


def test_html_pages_become_plain_paragraphs():
    html = '<div class=ar lang=ar><p>(p-٥)قَوْلُهُ <span class="qpc-hafs">﴿الحَمْدُ﴾</span> .</p><p>ثانية (p-١٢٣) تتمة</p></div>'
    assert plain_html(html) == 'قَوْلُهُ ﴿الحَمْدُ﴾ .\nثانية تتمة'
