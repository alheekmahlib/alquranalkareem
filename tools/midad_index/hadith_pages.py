"""صفحة كل حديث في كتابه من مكتبة التطبيق، لزر الانتقال إلى الكتاب.

    python hadith_pages.py ../../assets/json/midad_hadith_pages.json

الحديث في قاعدة الخادم وملف القسم برقمه لا بصفحته، فيُبحث عن نصه في الكتاب ثم يؤكد
الموضعَ رقمُه المطبوع في الصفحة، أو وقوعه بين صفحتي ما قبله وما بعده. وما لم يتأكد
يبقى بلا صفحة (null)، فلا يظهر له زر.

يُعاد تشغيله كلما تغيرت أحاديث الخادم أو ملف القسم. ويحفظ التطبيق من الخطأ إن نُسي
ذلك أن رقم الحديث محفوظ مع صفحته، فلا يُفتح إلا إن طابق المعروض.
"""
import bisect
import collections
import json
import os
import pathlib
import re
import sys
from multiprocessing import Pool

from library import _plain
from source import connect
from stem import unify

# الترمذي: ترقيم طبعة الرسالة غير الترقيم المعروف، فلا يُحتج به.
BOOKS = [
    ('صحيح البخاري', 1681, True), ('صحيح مسلم', 1727, True), ('سنن أبي داود', 117359, True),
    ('جامع الترمذي', 1363, False), ('سنن النسائي', 1339, True), ('سنن ابن ماجه', 98138, True),
]
RUN = 3  # كلمات متتابعة تُقارن معًا
SAME = 0.4  # أقل ما يتفق من النص ليكون الحديثَ نفسه
CLEAR = 0.6  # نص يكفي وحده ليُرتَّب به غيره، إن بَعُد عنه أقرب موضع آخر
MARGIN = 0.15
WINDOW = 12  # أوسع فرق بين صفحتي الجارين
HONORIFICS = re.compile('صلي الله عليه وسلم|رضي الله (?:تعالي )?عنه(?:ما|م|ا)?')
NUMBER = re.compile(r'^\W*(\d+)\s*(?:م\s*)?[-–]\s|\((\d+)\)', re.M)
DIGITS = str.maketrans('٠١٢٣٤٥٦٧٨٩', '0123456789')


def words(text):
    text = re.sub('[^\u0621-\u064A]+', ' ', unify(text.replace('ﷺ', ' ')).replace('ة', 'ه'))
    return HONORIFICS.sub(' ', re.sub(' +', ' ', text)).split()


def number(reference):
    found = re.search(r'حديث رقم (\d+)', reference)
    return int(found[1]) if found else 0


def match(texts, pages):
    """لكل نص: (نسبة ما اتفق، نسبة أقرب موضع آخر، الصفحة، كم كلمة سقطت من أوله)."""
    book, at = [], []
    for page, text in pages:
        found = words(text)
        book += found
        at += [page] * len(found)
    index = collections.defaultdict(list)
    for i in range(len(book) - RUN + 1):
        index[tuple(book[i:i + RUN])].append(i)
    for text in texts:
        asked = words(text)
        runs = max(1, len(asked) - RUN + 1)
        width = max(12, len(asked) // 6)
        found, first = collections.defaultdict(set), {}
        for j in range(runs):
            for i in index.get(tuple(asked[j:j + RUN]), ())[:60]:
                # نافذتان متداخلتان، فلا ينقسم الموضع الواحد بينهما.
                for place in ((i - j) // width, (i - j) // width + 1):
                    found[place].add(j)
                    first.setdefault(place, (j, i))
        if not found:
            yield 0, 0, None, 0
            continue
        ranked = sorted(found, key=lambda p: (-len(found[p]), p))
        best = ranked[0]
        other = next((len(found[p]) for p in ranked if abs(p - best) > 2), 0)
        j, i = first[best]
        yield len(found[best]) / runs, other / runs, at[i], j


def rising(places):
    """أطول تتابع لا تنقص صفحاته من [(موضع الحديث، صفحته)]."""
    tails, ends, before = [], [], []
    for i, (_, page) in enumerate(places):
        k = bisect.bisect_right(tails, page)
        tails[k:k + 1], ends[k:k + 1] = [page], [i]
        before.append(ends[k - 1] if k else None)
    out, i = [], ends[-1] if ends else None
    while i is not None:
        out.append(places[i])
        i = before[i]
    return out[::-1]


def locate(hadiths, pages, numbered=True):
    """hadiths: [(النص، رقمه)] بترتيب الكتاب. pages: [(رقم الصفحة، متنها)]. يعيد صفحة كل حديث أو None."""
    printed = collections.defaultdict(set)
    for page, text in pages if numbered else ():
        for a, b in NUMBER.findall(text.translate(DIGITS)):
            printed[int(a or b)].add(page)
    found = list(match([text for text, _ in hadiths], pages))
    sure = rising([(i, page) for i, (same, other, page, _) in enumerate(found)
                   if same >= CLEAR and same - other >= MARGIN])
    places = [i for i, _ in sure]
    out = []
    for i, ((_, n), (same, _, page, missing)) in enumerate(zip(hadiths, found)):
        if page is None or same < SAME:
            out.append(None)
            continue
        before, after = bisect.bisect_left(places, i), bisect.bisect_right(places, i)
        low = sure[before - 1][1] if before else pages[0][0]
        high = sure[after][1] if after < len(sure) else pages[-1][0]
        close = {p for p in printed[n] if low - 3 <= p <= high + 3} if high - low <= WINDOW else printed[n]
        # أول النص المتفق قد يقع في الصفحة التي بعد رقمه.
        agrees = any(page - 1 <= p <= page + 1 for p in close)
        in_order = low <= page <= high and high - low <= WINDOW
        if not agrees and (close or not in_order):
            out.append(None)
        else:
            out.append(page - 1 if missing > RUN and page not in close and page - 1 in close else page)
    return out


def _book(job):
    source, library, numbered = job
    path = pathlib.Path(os.environ['MIDAD_LIBRARY']) / f'{library}.json'
    book = json.loads(path.read_text('utf8'))
    book = book[0] if isinstance(book, list) else book
    rows = connect('hadith').execute(
        'SELECT row_id, text, reference FROM passages WHERE source = ? ORDER BY row_id', (source,)).fetchall()
    first = rows[0]['row_id']
    if [r['row_id'] for r in rows] != list(range(first, first + len(rows))):
        raise SystemExit(f'أرقام {source} غير متتابعة')
    numbers = [number(r['reference']) for r in rows]
    pages = [(p['page_number'], _plain(p['text'] or '')) for p in book['pages']]
    located = locate([(r['text'], n) for r, n in zip(rows, numbers)], pages, numbered)
    return {'source': source, 'library': book['info']['title'], 'server': first, 'numbers': numbers, 'pages': located}


def steps(values):
    """الفرق عن الذي قبله، فالملف أصغر. null يبقى null."""
    out, last = [], 0
    for value in values:
        out.append(None if value is None else value - last)
        last = last if value is None else value
    return out


def main(target):
    with Pool(len(BOOKS)) as pool:
        books = pool.map(_book, BOOKS)
    device = 1  # أرقام ملف القسم متتابعة على ترتيب الكتب نفسه
    for book in books:
        known = sum(p is not None for p in book['pages'])
        print(f"{book['source']}: {known} من {len(book['pages'])}")
        book['device'] = device
        device += len(book['pages'])
        book['numbers'], book['pages'] = steps(book['numbers']), steps(book['pages'])
    pathlib.Path(target).write_text(json.dumps(books, ensure_ascii=False, separators=(',', ':')), 'utf8')


if __name__ == '__main__':
    main(sys.argv[1])
