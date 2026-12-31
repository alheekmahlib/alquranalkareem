"""يجهّز ملفات الإصدار: يضغطها ويكتب أحجامها وبصماتها في كود التطبيق.

python release.py
"""

import gzip
import hashlib
import shutil
from pathlib import Path

OUT = Path(__file__).parent / '.work' / 'out'
DART = Path(__file__).parents[2] / 'lib/presentation/screens/ai_search/services/search_files.dart'
SECTIONS = ('quran_tafsir', 'hadith', 'aqeedah', 'fiqh', 'seerah')

HEADER = """part of '../ai_search.dart';

/// ملفات الإصدار الثالث من بحث مداد على الجهاز.
///
/// يكتبه `tools/midad_index/release.py`، فلا يُعدَّل يدويًا.
abstract final class SearchFiles {
"""


def packed(path):
    """النسخة المضغوطة، ولا تتغير بصمتها بتغير وقت البناء."""
    target = path.with_name(path.name + '.gz')
    if not target.exists() or target.stat().st_mtime < path.stat().st_mtime:
        with path.open('rb') as source, target.open('wb') as raw, \
                gzip.GzipFile(filename='', fileobj=raw, mode='wb', compresslevel=9, mtime=0) as out:
            shutil.copyfileobj(source, out, 1 << 20)
    return target


def entry(name, tag):
    path = OUT / name
    with path.open('rb') as source:
        digest = hashlib.file_digest(source, 'sha256').hexdigest()
    return (f"SearchFile(name: '{name}', tag: '{tag}', bytes: {path.stat().st_size}, "
            f"downloadBytes: {packed(path).stat().st_size}, sha256: '{digest}')")


def main():
    lines = [f"static const model = {entry('model.onnx', 'semantic_shared_v3')};",
             f"static const tokenizer = {entry('tokenizer.json', 'semantic_shared_v3')};",
             'static const sections = {']
    for section in SECTIONS:
        if (OUT / f'{section}.sqlite').exists():
            lines.append(f"'{section}': {entry(f'{section}.sqlite', f'semantic_{section}_v3')},")
    DART.write_text(HEADER + '\n'.join(lines) + '\n};\n}\n', 'utf8')
    print(f'اكتب التنسيق: dart format {DART.name}')


if __name__ == '__main__':
    main()
