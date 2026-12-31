"""قراءة كتب مكتبة التطبيق (إصدارات Islamic_database): المتن وحده وعناوين أبوابه.

الصفحة HTML: فقرات <p>، وحواشي المحقق في <p class="hamesh">، والفهرس في info.toc.
"""
import collections
import html
import re

from stem import unify

NOTES = re.compile(r'<p class="hamesh">.*?</p>', re.S)
BREAK = re.compile(r'</p>|<br\s*/?>')
TAG = re.compile(r'<[^>]+>')
# عناوين تفصل بين النصوص ولا تصفها.
NAMELESS = re.compile(r'(?:فصل|فرع|مساله|تنبيه|الشرح)?|الجز .*')
TITLE_WORDS = 14


def parse_book(book, first=1):
    """first: أول صفحة من كلام المؤلف، وما قبلها مقدمة المحقق.

    يعيد (صفوف الصفحات، عناوين كل صفحة) كما تطلبها chunk_book.
    """
    rows = []
    for page in book['pages']:
        text = _plain(page['text'] or '')
        if text and page['page_number'] >= first:
            rows.append({'id': page['page_number'], 'text': text, 'page': str(page['page_number'])})
    return rows, {page: found for page, found in _titles(book['info']).items() if page >= first}


def _plain(text):
    text = re.sub(r'\s+', ' ', NOTES.sub('', text))
    lines = html.unescape(TAG.sub('', BREAK.sub('\n', text))).split('\n')
    return '\n'.join(filter(None, (re.sub(r'\s+', ' ', line).strip() for line in lines)))


def _titles(info):
    out = collections.defaultdict(list)

    def walk(items, path):
        # العنصر عنوان، أو [عنوان، [ما تحته]].
        for item in items:
            node, below = (item, []) if isinstance(item, dict) else item
            add(node, path)
            walk(below, [*path, node['text']])

    def add(item, path):
        out[int(item['page'])].append((item['text'], _display([*path, item['text']])))

    walk(info['toc'], [])
    # الفهرس يذكر «فصل» مرة في الصفحة وإن تكرر فيها، وpage_chapters يذكرها كلها.
    for page, names in (info.get('page_chapters') or {}).items():
        known = out[int(page)]
        if len(names) > len(known):
            shown = dict(known)
            last = known[-1][1] if known else ''
            out[int(page)] = [(name, shown.get(name, last)) for name in names]
    return dict(out)


def _display(path):
    parts = []
    for name in path:
        plain = re.sub('ة', 'ه', unify(name))
        if NAMELESS.fullmatch(plain) or (parts and parts[-1] == name):
            continue
        words = name.split()
        parts.append(' '.join(words[:TITLE_WORDS]) + ('…' if len(words) > TITLE_WORDS else ''))
    return ' ‹ '.join(parts[-3:])
