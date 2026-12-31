from library import parse_book

HTML = '<div data-page-id="1" data-page-num="55"> {} </div>'


def book(pages, toc=(), extra=None):
    return {
        'info': {'title': 'كتاب المثال', 'author': 'المؤلف', 'toc': list(toc), 'page_chapters': extra or {}},
        'pages': [{'page_number': n, 'page': 55, 'text': t and HTML.format(t)} for n, t in pages],
    }


def test_editor_footnotes_are_left_out():
    rows, _ = parse_book(book([(1, '<p>متن الكتاب <span class="c2">(١)</span>.</p><hr><p class="hamesh">(١) في م: "معلوم".<br>(٢) تحريف.</p>')]))
    assert rows == [{'id': 1, 'page': '1', 'text': 'متن الكتاب (١).'}]


def test_paragraphs_stay_on_their_own_lines():
    rows, _ = parse_book(book([(1, '<p>الأولى<br>تتمتها</p><p>الثانية</p>')]))
    assert rows[0]['text'] == 'الأولى\nتتمتها\nالثانية'


def test_line_breaks_inside_the_source_are_spaces():
    rows, _ = parse_book(book([(1, '<p>كلمة\nأخرى  &quot;ثالثة&quot;</p>')]))
    assert rows[0]['text'] == 'كلمة أخرى "ثالثة"'


def test_empty_pages_are_skipped():
    rows, _ = parse_book(book([(1, None), (2, '<p>نص</p>')]))
    assert [r['id'] for r in rows] == [2]


def test_titles_carry_the_path_above_them():
    toc = [
        {'page': 1, 'text': 'مقدمة'},
        [{'page': 2, 'text': 'كتاب الطهارة'}, [[{'page': 2, 'text': 'باب الوضوء'}, [{'page': 3, 'text': 'فصل في السواك'}]], {'page': 4, 'text': 'باب الغسل'}]],
    ]
    _, titles = parse_book(book([(1, '<p>أ</p>')], toc))
    assert titles == {
        1: [('مقدمة', 'مقدمة')],
        2: [('كتاب الطهارة', 'كتاب الطهارة'), ('باب الوضوء', 'كتاب الطهارة ‹ باب الوضوء')],
        3: [('فصل في السواك', 'كتاب الطهارة ‹ باب الوضوء ‹ فصل في السواك')],
        4: [('باب الغسل', 'كتاب الطهارة ‹ باب الغسل')],
    }


def test_headings_without_a_name_split_but_show_the_path_only():
    toc = [[{'page': 1, 'text': 'الجزء ١ [طبقة ١]'}, [[{'page': 1, 'text': 'باب المياه'}, [{'page': 2, 'text': 'فصل'}]]]]]
    _, titles = parse_book(book([(1, '<p>أ</p>')], toc, {'2': ['فصل', 'فصل']}))
    assert titles[1] == [('الجزء ١ [طبقة ١]', ''), ('باب المياه', 'باب المياه')]
    assert titles[2] == [('فصل', 'باب المياه'), ('فصل', 'باب المياه')]


def test_long_headings_are_shortened_for_display():
    name = ' '.join(['كلمة'] * 30)
    _, titles = parse_book(book([(1, '<p>أ</p>')], [{'page': 1, 'text': name}]))
    assert titles[1] == [(name, ' '.join(['كلمة'] * 14) + '…')]


def test_editor_introduction_is_left_out():
    rows, titles = parse_book(book([(1, '<p>وصف النسخ</p>'), (2, '<p>متن</p>')], [{'page': 1, 'text': 'مقدمة التحقيق'}]), first=2)
    assert [r['id'] for r in rows] == [2]
    assert titles == {}


def test_sibling_after_a_plain_title_is_not_its_child():
    toc = [{'page': 1, 'text': 'مقدمة'}, [{'page': 2, 'text': 'باب'}, [{'page': 3, 'text': 'مسألة أولى'}]]]
    _, titles = parse_book(book([(1, '<p>أ</p>')], toc))
    assert titles[2] == [('باب', 'باب')]
    assert titles[3] == [('مسألة أولى', 'باب ‹ مسألة أولى')]
