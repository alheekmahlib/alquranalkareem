"""يقارن صيغ المتجه لكل قسم بأسئلة الضبط وحدها: النص، أو العنوان ثم النص، أو وسطهما.

    python choose.py quran_tafsir aqeedah hadith fiqh seerah

أسئلة التفسير مجموعة واحدة لا مجموعة ضبط لها، فلا تُترك صيغة بقية الأقسام فيه إلا لفرق بيّن.
"""
import collections
import json
import sys
import tempfile

import numpy as np

import model
from build_model import project, projection
from embed import WORK, load_vectors
from measure import HERE, answers, tafsir_ranks
from section import Section, build, open_section
from source import load

TUNING = ('tuned122', 'new_dev')


def encode_questions(questions):
    import torch

    encoder = model.load_torch(model.fetch(WORK / 'pired'), 'cpu', torch.float32)
    tok = model.tokenizer(WORK / 'pired', model.MAX_QUERY)
    with torch.no_grad():
        return np.concatenate([encoder.embed(torch.tensor([tok.encode(model.QUERY + q['question']).ids])).numpy() for q in questions])


def main(names):
    questions = [q for q in json.loads((HERE / 'questions/questions.json').read_text('utf8')) if q['set'] in TUNING]
    vectors = encode_questions(questions)
    tafsir = json.loads((HERE / 'questions/tafsir.json').read_text('utf8')) if 'quran_tafsir' in names else []
    tafsir_vectors = encode_questions(tafsir) if tafsir else None
    for name in names:
        passages = load(name)
        for variant in ('text', 'title', 'both'):
            axes = projection({name: variant})
            with tempfile.TemporaryDirectory() as folder:
                stored = project(load_vectors(name, variant), axes)
                section = Section(open_section(build(f'{folder}/x.sqlite', name, passages, stored, 'x')))
                out = collections.defaultdict(list)
                if name == 'quran_tafsir':
                    out['tafsir'], _ = tafsir_ranks(section, tafsir, project(tafsir_vectors, axes))
                for q, v in zip(questions, project(vectors, axes)):
                    if q['section'] == name:
                        found = [passages[i - 1]['text'] for i, _ in section.search(q['question'], v)[:10]]
                        out[q['set']].append(next((n for n, t in enumerate(found, 1) if answers(q, t, True)), 0))
            cells = [f"{g} أولى {sum(r == 1 for r in rs)} خمس {sum(0 < r <= 5 for r in rs)} من {len(rs)} MRR {np.mean([1 / r if r else 0 for r in rs]):.3f}" for g, rs in out.items()]
            print(name, variant, ' | '.join(cells), flush=True)


if __name__ == '__main__':
    main(sys.argv[1:])
