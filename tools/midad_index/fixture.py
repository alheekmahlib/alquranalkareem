"""يكتب بيانات اختبار نسخة Dart من البحث، من الملفات النهائية في ‎.work/out.

    python fixture.py ../../test/fixtures/midad      قسم صغير، يُحفظ في git
    python fixture.py --full .work/parity            نتائج كل الأسئلة على كامل الأقسام
"""
import base64
import gzip
import json
import pathlib
import sys

import numpy as np

from build_model import OUT, Onnx, project
from embed import WORK, load_vectors
from measure import HERE
from section import Section, build, open_section
from source import load

LIMIT = 15


def expected(section, name, questions, encode):
    out = []
    for question in questions:
        vector = encode(question).astype('<f4')
        found = section.search(question, vector)[:LIMIT]
        out.append({
            'section': name, 'question': question, 'vector': base64.b64encode(vector.tobytes()).decode(),
            'ids': [i for i, _ in found], 'scores': [round(score, 6) for _, score in found],
        })
    return out


def small(folder, encode):
    """150 حديثًا: أقرب النتائج لاثني عشر سؤالًا، ومعها أحاديث متفرقة."""
    full = Section(open_section(OUT / 'hadith.sqlite'))
    questions = [q['question'] for q in json.loads((HERE / 'questions/questions.json').read_text('utf8')) if q['section'] == 'hadith'][::5][:12]
    pick = dict.fromkeys(i for q in questions for i, _ in full.search(q, encode(q))[:8])
    pick |= dict.fromkeys(range(1, full.meta['count'], full.meta['count'] // 60))
    pick = sorted(pick)[:150]
    passages = load('hadith')
    variant = json.loads((WORK / 'variants.json').read_text())['hadith']
    vectors = project(load_vectors('hadith', variant), np.load(WORK / 'axes.npy'))
    path = build(folder / 'section.sqlite', 'hadith', [passages[i - 1] for i in pick], vectors[[i - 1 for i in pick]], full.meta['model'])
    section = Section(open_section(path))
    searches = expected(section, 'hadith', questions, encode)
    (folder / 'section.json').write_text(json.dumps(
        {'passage': section.passage(searches[0]['ids'][0]), 'searches': searches}, ensure_ascii=False, indent=1), 'utf8')
    (folder / 'tokenizer.json.gz').write_bytes(gzip.compress((OUT / 'tokenizer.json').read_bytes(), 9, mtime=0))
    print(len(pick), 'حديثًا', path.stat().st_size, 'بايت')


def whole(folder, encode):
    folder.mkdir(parents=True, exist_ok=True)
    questions = json.loads((HERE / 'questions/questions.json').read_text('utf8'))
    out = []
    for name in ('aqeedah', 'hadith', 'fiqh', 'seerah'):
        section = Section(open_section(OUT / f'{name}.sqlite'))
        out += expected(section, name, [q['question'] for q in questions if q['section'] == name], encode)
    tafsir = [q for file in ('tafsir', 'tafsir_new') for q in json.loads((HERE / f'questions/{file}.json').read_text('utf8'))]
    out += expected(Section(open_section(OUT / 'quran_tafsir.sqlite')), 'quran_tafsir', [q['question'] for q in tafsir], encode)
    (folder / 'searches.json').write_text(json.dumps(out, ensure_ascii=False), 'utf8')
    print(len(out), 'سؤالًا')


if __name__ == '__main__':
    run = whole if sys.argv[1] == '--full' else small
    run(pathlib.Path(sys.argv[-1]), Onnx())
