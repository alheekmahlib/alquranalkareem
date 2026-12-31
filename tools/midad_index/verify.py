"""فحوص إلزامية قبل نشر ملفات ‎.work/out. يتوقف عند أول خلل.

    python verify.py ../../assets/json/collections_v2.json
"""
import json
import pathlib
import re
import sys

import numpy as np

import model
from build_model import OUT, Onnx
from embed import WORK
from section import DIM, FORMAT, Section, open_section
from source import SECTIONS, load
from stem import is_footnotes
from tafsir import AYAH_BOOK, BOOKS

# ليسا في مكتبة التطبيق، فلا زر انتقال لهما.
NOT_IN_LIBRARY = {'كتاب فقه السنة', 'كتاب الرحيق المختوم'}


def check(ok, what):
    print('✓' if ok else '✗', what, flush=True)
    if not ok:
        raise SystemExit(1)


def main(collections):
    library = {
        re.sub(r'\s+', ' ', b['bookFullName']).strip()
        for c in json.loads(pathlib.Path(collections).read_text('utf8')) for b in c['booksType']
    }
    digest = model.sha256(OUT / 'model.onnx')
    encode = Onnx()
    probe = 'ما حكم صيام يوم عرفة لغير الحاج؟'
    check(abs(np.linalg.norm(encode(probe)) - 1) < 1e-3 and encode(probe).shape == (DIM,), 'ناتج النموذج متجه مطبَّع من 256')
    check(float(encode(probe) @ encode('ما فضل صيام يوم عرفة؟')) > float(encode(probe) @ encode('كيف قسمت الغنائم؟')) + 0.1, 'السؤال القريب أقرب من البعيد')
    for name in SECTIONS:
        section, passages = Section(open_section(OUT / f'{name}.sqlite')), load(name)
        db, meta = section.db, section.meta
        check((meta['name'], meta['format'], meta['dim'], meta['model']) == (name, FORMAT, DIM, digest), f'{name}: الصيغة وبصمة النموذج')
        counts = [db.execute(f'SELECT count(*) FROM {t}').fetchone()[0] for t in ('passages', 'passages_fts')]
        check(counts == [len(passages)] * 2 and len(section.vectors) == meta['count'] == len(passages), f'{name}: {len(passages)} قطعة ومتجه وصف كلمات')
        stored = [r[0] for r in db.execute('SELECT body FROM passages ORDER BY id')]
        check(stored == [p['text'] for p in passages], f'{name}: النصوص مطابقة للمصدر')
        books = {r[0] for r in db.execute('SELECT name FROM books')}
        if name == 'quran_tafsir':
            ayahs = db.execute("SELECT count(*) FROM passages JOIN books b ON b.id = book_id WHERE b.name = ?", (AYAH_BOOK,)).fetchone()[0]
            check(ayahs == 6236 and books == {AYAH_BOOK, *(book for _, book, _ in BOOKS)}, 'quran_tafsir: الآيات كلها والتفاسير الستة')
        elif name != 'hadith':
            check(books <= library | NOT_IN_LIBRARY, f'{name}: أسماء الكتب كما في المكتبة')
        else:
            check(all(r[0] for r in db.execute('SELECT origin_id FROM passages')), 'hadith: لكل حديث مصدر نصه')
        check(sum(map(is_footnotes, stored)) < len(stored) * 0.05, f'{name}: الحواشي نادرة')
        check(db.execute('PRAGMA integrity_check').fetchone()[0] == 'ok', f'{name}: سلامة الملف')
    for path in sorted(OUT.glob('*')):
        print(f'{path.stat().st_size:>12}  {model.sha256(path)}  {path.name}')


if __name__ == '__main__':
    main(sys.argv[1])
