"""ملف القسم: SQLite واحد فيه النصوص وفهرس الكلمات والمتجهات، والبحث المرجعي فيه.

    meta          name, format, model, dim, count
    books         الاسم كاملًا كما في مكتبة التطبيق، فزر الانتقال إلى الكتاب يعتمد عليه
    chapters      عناوين الأبواب بمساراتها
    origins       الجهة التي أُخذ منها النص الرقمي، حيث يُشترط ذكرها
    passages      النص بتشكيله. matn: موضع المتن بعد الإسناد
    passages_fts  كلمات stem.py للباب والمتن، بلا نسخة من النص
    vectors       int8 متتابعة، في كل صف 4096 متجهًا أولها للقطعة first

أرقام القطع متتابعة من 1. يُمسح القسم كله لكل سؤال (10 مللي ثانية بـ Dart على M4
لأكبر قسم)، فالترشيح بالإشارات أسقط ثلث أقرب عشر قطع. تطبيق Flutter يطبّق search
نفسها، ويُختبر على ملف صغير بنتائج هذه النسخة.
"""
import collections
import pathlib
import sqlite3

import numpy as np

from stem import expand_term, query_terms, search_tokens

FORMAT = 3
DIM = 256
ORIGINS = {
    1: 'برنامج جوامع الكلم (إسلام ويب)',
    2: 'موقع sunnah.com',
    3: 'مدونة OpenITI (CC BY-NC-SA 4.0)',
}
VECTOR_ROWS = 4096
LIST = 50
RANK_K = 10
MEANING_WEIGHT = 2
# قيسا بـ measure.py: ما يزيده كل كتاب آخر وجد الآية، وكم آية مختلفة تتقدم.
AGREEMENT = 0.5
DISTINCT = 5

SCHEMA = """
PRAGMA page_size = 8192;
PRAGMA journal_mode = OFF;
CREATE TABLE meta (key TEXT PRIMARY KEY, value) WITHOUT ROWID;
CREATE TABLE books (id INTEGER PRIMARY KEY, name TEXT NOT NULL, author TEXT NOT NULL);
CREATE TABLE chapters (id INTEGER PRIMARY KEY, title TEXT NOT NULL);
CREATE TABLE origins (id INTEGER PRIMARY KEY, name TEXT NOT NULL);
CREATE TABLE passages (
  id INTEGER PRIMARY KEY,
  book_id INTEGER NOT NULL REFERENCES books,
  chapter_id INTEGER REFERENCES chapters,
  origin_id INTEGER REFERENCES origins,
  reference TEXT NOT NULL,
  matn INTEGER NOT NULL,
  body TEXT NOT NULL
);
CREATE VIRTUAL TABLE passages_fts USING fts5(
  title, body, content='', detail='full', tokenize='unicode61 remove_diacritics 0'
);
CREATE TABLE vectors (first INTEGER PRIMARY KEY, v BLOB NOT NULL);
"""


def quantize(vectors):
    top = np.abs(vectors).max(axis=1, keepdims=True)
    return np.round(vectors / top * 127).astype(np.int8)


def build(path, name, passages, vectors, model):
    if vectors.shape != (len(passages), DIM):
        raise ValueError(f'{vectors.shape} لا تطابق {len(passages)} قطعة')
    path = pathlib.Path(path)
    path.unlink(missing_ok=True)
    db = sqlite3.connect(path)
    db.executescript(SCHEMA)
    books, chapters = {}, {}
    for p in passages:
        books.setdefault((p['book'], p['author']), len(books) + 1)
        if p['title']:
            chapters.setdefault(p['title'], len(chapters) + 1)
    used = {p['origin'] for p in passages} - {None}
    db.executemany('INSERT INTO books VALUES (?, ?, ?)', [(i, *book) for book, i in books.items()])
    db.executemany('INSERT INTO chapters VALUES (?, ?)', [(i, title) for title, i in chapters.items()])
    db.executemany('INSERT INTO origins VALUES (?, ?)', [(i, ORIGINS[i]) for i in sorted(used)])
    db.executemany(
        'INSERT INTO passages VALUES (?, ?, ?, ?, ?, ?, ?)',
        ((i, books[p['book'], p['author']], chapters.get(p['title']), p['origin'], p['page'], p['matn'], p['text'])
         for i, p in enumerate(passages, 1)),
    )
    db.executemany(
        'INSERT INTO passages_fts (rowid, title, body) VALUES (?, ?, ?)',
        ((i, ' '.join(search_tokens(p['title'])), ' '.join(search_tokens(p.get('search') or p['text'][p['matn']:])))
         for i, p in enumerate(passages, 1)),
    )
    small = quantize(vectors)
    db.executemany('INSERT INTO vectors VALUES (?, ?)', (
        (at + 1, small[at:at + VECTOR_ROWS].tobytes()) for at in range(0, len(small), VECTOR_ROWS)))
    db.executemany('INSERT INTO meta VALUES (?, ?)', [
        ('name', name), ('format', FORMAT), ('model', model), ('dim', DIM), ('count', len(passages)),
    ])
    db.execute("INSERT INTO passages_fts (passages_fts) VALUES ('optimize')")
    db.commit()
    db.execute('VACUUM')
    db.close()
    return path


def open_section(path):
    db = sqlite3.connect(f'{pathlib.Path(path).resolve().as_uri()}?mode=ro', uri=True)
    db.row_factory = sqlite3.Row
    return db


def fused_scores(meaning, words):
    """دمج الترتيبين بالرتب، والمعنى مقدَّم: {رقم القطعة: درجتها}."""
    score = collections.defaultdict(float)
    for weight, ranked in ((MEANING_WEIGHT, meaning), (1, words)):
        for rank, i in enumerate(ranked[:LIST], 1):
            score[i] += weight / (RANK_K + rank)
    return dict(score)


def by_score(score):
    return sorted(score, key=lambda i: -score[i])


def fuse(meaning, words):
    return by_score(fused_scores(meaning, words))


def agree(scores, places):
    """ترتيب نصوص التفسير: ترتفع الآية التي وجدتها كتب عدة، وأول النصوص عن آيات مختلفة.

    places: {رقم القطعة: (مرجعها «سورة:آية» أو «سورة:أولى-أخيرة»، رقم كتابها)}
    """
    spans = {i: ayah_span(places[i][0]) for i in scores}
    raised = {}
    for i in scores:
        others = {}
        for j, score in scores.items():
            book = places[j][1]
            if book != places[i][1] and overlap(spans[i], spans[j]):
                others[book] = max(others.get(book, 0), score)
        # لا sum: تجمع الكسور في بايثون 3.12 بدقة أعلى من Dart، فيختلف ترتيب المتساوي.
        support = 0.0
        for score in others.values():
            support += score
        raised[i] = scores[i] + AGREEMENT * support
    ranked = by_score(raised)
    first = []
    for i in ranked:
        if len(first) < DISTINCT and not any(overlap(spans[i], spans[j]) for j in first):
            first.append(i)
    return first + [i for i in ranked if i not in first]


def ayah_span(reference):
    surah, _, ayahs = reference.partition(':')
    first, _, last = ayahs.partition('-')
    return int(surah), int(first), int(last or first)


def overlap(a, b):
    return a[0] == b[0] and a[1] <= b[2] and b[1] <= a[2]


class Section:
    def __init__(self, db):
        self.db = db
        self.meta = dict(tuple(r) for r in db.execute('SELECT key, value FROM meta'))
        rows = db.execute('SELECT v FROM vectors ORDER BY first')
        self.vectors = np.frombuffer(b''.join(r[0] for r in rows), np.int8).reshape(-1, DIM).astype(np.float32)
        self.lengths = np.linalg.norm(self.vectors, axis=1)

    def search(self, question, query):
        """[(رقم القطعة، قربها من السؤال)]، الأفضل أولًا."""
        near = self._near(query)
        scores = fused_scores([i for i, _ in self.meaning(query)], self.words(question))
        ranked = agree(scores, self._places(scores)) if self.meta['name'] == 'quran_tafsir' else by_score(scores)
        return [(i, float(near[i - 1])) for i in ranked]

    def _places(self, ids):
        rows = self.db.execute(f"SELECT id, reference, book_id FROM passages WHERE id IN ({','.join(map(str, ids))})")
        return {i: (reference, book) for i, reference, book in rows}

    def meaning(self, query):
        near = self._near(query)
        return [(int(i) + 1, float(near[i])) for i in np.argsort(-near, kind='stable')[:LIST]]

    def _near(self, query):
        return self.vectors @ query / self.lengths

    def words(self, question):
        terms = [expand_term(t) for t in query_terms(question)]
        if not terms:
            return []
        match = ' OR '.join(f'"{w}"' for forms in terms for w in forms)
        sql = 'SELECT rowid FROM passages_fts WHERE passages_fts MATCH ? ORDER BY bm25(passages_fts, 2.0, 1.0), rowid LIMIT ?'
        return [r[0] for r in self.db.execute(sql, (match, LIST))]

    def passage(self, i):
        return dict(self.db.execute(
            'SELECT p.id, p.body, p.matn, p.reference, b.name AS book, b.author, c.title, o.name AS origin '
            'FROM passages p JOIN books b ON b.id = p.book_id LEFT JOIN chapters c ON c.id = p.chapter_id '
            'LEFT JOIN origins o ON o.id = p.origin_id WHERE p.id = ?', (i,)).fetchone())
