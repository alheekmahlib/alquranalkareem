"""نصوص الأقسام مقطّعة.

الكتب من ملفات مكتبة التطبيق (إصدارات Islamic_database)، ففيها المتن مفصول عن
الحواشي وعناوين الأبواب. الحديث، وكتابان ليسا في المكتبة، من قواعد خادم البحث.

MIDAD_SOURCE: مجلد books.db وseerah.db وhadith.db، للقراءة فقط.
MIDAD_LIBRARY: مجلد كتب المكتبة، ‎<رقم الكتاب>.json.
MIDAD_TAFSIR: مجلد التفاسير، انظر tafsir.py.
"""
import json
import os
import pathlib
import sqlite3

from chunking import chunk_book
from library import parse_book
from tafsir import load_tafsir

SECTIONS = {'quran_tafsir': None, 'aqeedah': 'books', 'fiqh': 'books', 'seerah': 'seerah', 'hadith': 'hadith'}


# رقم الكتاب في المكتبة، وأول صفحة بعد مقدمة المحقق.
LIBRARY = {
    'aqeedah': {8352: 1, 390: 106, 1395: 23, 11318: 1, 18098: 2},
    'fiqh': {6910: 59, 2186: 1, 21739: 1, 11230: 1},
    'seerah': {10906: 167, 4445: 1, 9783: 1, 31465: 1},
}


def _folder(name):
    if not os.environ.get(name):
        raise SystemExit(f'{name} غير معرّف، انظر README.md')
    return pathlib.Path(os.environ[name])


def connect(name):
    path = _folder('MIDAD_SOURCE') / f'{name}.db'
    db = sqlite3.connect(f'{path.resolve().as_uri()}?mode=ro', uri=True)
    db.row_factory = sqlite3.Row
    return db


def load(section):
    """[{book, author, text, title, page, matn}] بترتيب الكتاب. matn موضع المتن بعد الإسناد.

    وفي قسم التفسير: search ما يُبحث فيه بدل text، وcontext ما يُضم إليه بدل title.
    """
    if section == 'quran_tafsir':
        return load_tafsir(_folder('MIDAD_TAFSIR'))
    db = connect(SECTIONS[section])
    if section == 'hadith':
        return [
            {'book': r['source'], 'author': r['author'], 'text': r['text'], 'title': r['chapter'],
             'page': r['reference'], 'matn': r['matn_start'], 'origin': r['origin']}
            for r in db.execute('SELECT * FROM passages ORDER BY row_id')
        ]
    out, names = [], set()
    for number, first in LIBRARY[section].items():
        book = json.loads((_folder('MIDAD_LIBRARY') / f'{number}.json').read_text('utf8'))
        book = book[0] if isinstance(book, list) else book
        name, author = book['info']['title'], book['info']['author']
        names.add(name)
        out += _chunks(name, author, *parse_book(book, first))

    titles = {r['row_id']: [(r['title'], r['title'])] for r in db.execute('SELECT row_id, title FROM chapters')}
    rest = {}
    for r in db.execute('SELECT * FROM passages WHERE section = ? ORDER BY original_id', (section,)):
        if r['source'] not in names:
            rest.setdefault((r['source'], r['author']), []).append(
                {'id': r['row_id'], 'text': r['text'], 'page': r['reference'].rpartition('ص ')[2]}
            )
    for (name, author), rows in rest.items():
        out += _chunks(name, author, rows, titles)
    return out


def _chunks(name, author, rows, titles):
    return [{'book': name, 'author': author, 'matn': 0, 'origin': None, **chunk} for chunk in chunk_book(rows, titles)]
