"""يضمّن نصوص قسم ويحفظ المتجهات في ‎.work.

    python embed.py hadith text     المتن وحده
    python embed.py hadith title    الباب ثم المتن
"""
import hashlib
import pathlib
import sys
import time

import numpy as np

import model
from source import load
from stem import strip_marks

WORK = pathlib.Path(__file__).parent / '.work'


def passage_text(passage, with_title):
    body = strip_marks(passage['text'][passage['matn']:])
    title = strip_marks(passage['title'])
    return f'{title}. {body}' if with_title and title else body


def digest(texts):
    """بصمة النصوص، تُحفظ مع المتجهات فلا تُستعمل مع تقطيع آخر."""
    return hashlib.sha256('\n'.join(texts).encode()).hexdigest()


def load_vectors(section, variant, folder=WORK / 'emb'):
    """variant: text أو title، أو both وهو وسط المتجهين."""
    if variant != 'both':
        return np.load(folder / f'{section}.{variant}.npy').astype(np.float32)
    out = load_vectors(section, 'text', folder) + load_vectors(section, 'title', folder)
    return out / np.linalg.norm(out, axis=1, keepdims=True)


def main(section, variant):
    passages = load(section)
    texts = [passage_text(p, variant == 'title') for p in passages]
    started = time.time()

    def log(done, total):
        print(f'{section} {variant} {done}/{total} {done / (time.time() - started):.0f}/s', flush=True)

    vectors = model.embed_passages(model.fetch(WORK / 'pired'), texts, log=log)
    out = WORK / 'emb' / f'{section}.{variant}.npy'
    out.parent.mkdir(parents=True, exist_ok=True)
    np.save(out, vectors)
    out.with_suffix('.sha256').write_text(digest(texts))
    print('حُفظ', out.name, vectors.shape, f'{time.time() - started:.0f}s', flush=True)


if __name__ == '__main__':
    main(*sys.argv[1:3])
