"""يبني ملفات الأقسام في ‎.work/out من النصوص والمتجهات ونموذج build_model.py.

    python build_section.py aqeedah hadith fiqh seerah
"""
import gzip
import json
import shutil
import sys

import numpy as np

import model
from build_model import OUT, project
from embed import WORK, digest, load_vectors, passage_text
from section import build
from source import load


def main(section):
    variant = json.loads((WORK / 'variants.json').read_text())[section]
    passages = load(section)
    for part in ('text', 'title') if variant == 'both' else (variant,):
        stored = (WORK / 'emb' / f'{section}.{part}.sha256').read_text()
        if stored != digest([passage_text(p, part == 'title') for p in passages]):
            raise SystemExit(f'نصوص {section} تغيّرت بعد تضمينها، أعد: python embed.py {section} {part}')
    vectors = project(load_vectors(section, variant), np.load(WORK / 'axes.npy'))
    path = build(OUT / f'{section}.sqlite', section, passages, vectors, model.sha256(OUT / 'model.onnx'))
    with open(path, 'rb') as source, gzip.GzipFile(f'{path}.gz', 'wb', 9, mtime=0) as target:
        shutil.copyfileobj(source, target)
    print(section, len(passages), 'قطعة', path.stat().st_size, 'مضغوطًا', path.with_suffix('.sqlite.gz').stat().st_size, flush=True)


if __name__ == '__main__':
    for name in sys.argv[1:]:
        main(name)
