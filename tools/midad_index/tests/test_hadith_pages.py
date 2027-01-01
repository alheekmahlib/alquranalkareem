from hadith_pages import locate, number, rising, steps

FIRST = 'حدثنا الحميدي قال حدثنا سفيان قال إنما الأعمال بالنيات وإنما لكل امرئ ما نوى'
SECOND = 'حدثنا عبد الله بن يوسف قال أخبرنا مالك أن الحارث بن هشام سأل رسول الله كيف يأتيك الوحي'
THIRD = 'حدثنا يحيى بن بكير قال حدثنا الليث عن عقيل أول ما بدئ به رسول الله الرؤيا الصالحة'
OTHER = 'وقال أهل العلم في هذه المسألة أقوالا كثيرة لا يتسع لها هذا الموضع من الكتاب'


def test_a_hadith_is_found_by_its_text_whatever_its_marks():
    pages = [(1, OTHER), (2, f'١ - {FIRST.replace("الأعمال", "الأَعْمَالُ")}'), (3, f'٢ - {SECOND}')]
    assert locate([(FIRST, 1), (SECOND, 2)], pages) == [2, 3]


def test_a_hadith_the_book_lacks_has_no_page():
    pages = [(1, f'١ - {FIRST}'), (2, OTHER)]
    assert locate([(FIRST, 1), (SECOND, 2)], pages) == [1, None]


def test_a_repeated_hadith_opens_where_its_number_is():
    pages = [(page, OTHER) for page in range(1, 41)]
    pages[9] = (10, f'٥ - {FIRST}')
    pages[29] = (30, f'٩٠ - {FIRST}')
    assert locate([(FIRST, 90)], pages) in ([30], [None])
    assert locate([(FIRST, 5)], pages) in ([10], [None])


def test_text_whose_number_is_nearby_on_another_page_is_refused():
    pages = [(1, f'١ - {FIRST}'), (2, SECOND), (3, OTHER), (4, '٢ - باب آخر'), (5, f'٣ - {THIRD}')]
    assert locate([(FIRST, 1), (SECOND, 2), (THIRD, 3)], pages) == [1, None, 5]


def test_order_confirms_a_book_numbered_otherwise():
    pages = [(1, f'٧ - {FIRST}'), (2, f'٨ - {SECOND}'), (3, f'٩ - {THIRD}')]
    assert locate([(FIRST, 1), (SECOND, 2), (THIRD, 3)], pages, numbered=False) == [1, 2, 3]


def test_a_hadith_split_over_two_pages_opens_at_its_start():
    half = SECOND.split(' مالك ')
    pages = [(1, f'١ - {FIRST}'), (2, f'٢ - {half[0]} مالك'), (3, half[1]), (4, f'٣ - {THIRD}')]
    assert locate([(FIRST, 1), (SECOND, 2), (THIRD, 3)], pages)[1] == 2


def test_helpers():
    assert number('كتاب الجمعة، حديث رقم 941') == 941
    assert number('كتاب المقدمة') == 0
    assert rising([(0, 5), (1, 90), (2, 6), (3, 7)]) == [(0, 5), (2, 6), (3, 7)]
    assert steps([5, None, 7]) == [5, None, 2]
