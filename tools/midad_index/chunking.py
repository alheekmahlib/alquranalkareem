"""يعيد تركيب نص الكتاب من صفوفه المتتالية، ثم يقطعه عند العناوين والجمل.

الصفوف في المصدر مقصوصة كل 500 حرف تقريبًا في منتصف الجمل. لا يضيع حرف ولا يتكرر:
وصل القطع بترتيبها يعيد نص الكتاب.
"""
import bisect
import re

from stem import MARKS, unify

# بالأحرف بلا تشكيل.
TARGET = 550
CAP = 800
SHORT = 60

# القوس المعقوف عنوان، إلا «[النور: ٥٥]» فهو من الآية.
SENTENCE_END = re.compile(
    r'(?<=[.؟!])\s+(?=\S)|\s+(?=\[(?![^\]]{2,20}:\s*[0-9٠-٩]))|\s*\n\s*(?=\S)'
)
CLAUSE_END = re.compile(r'(?<=[،؛,:])\s+(?=\S)')
SPACE = re.compile(r'\s+(?=\S)')


def letters(text):
    return len(MARKS.sub('', text))


def chunk_book(rows, titles):
    """rows: صفوف كتاب واحد بترتيبها {id, text, page}. titles: رقم الصف ← العناوين التي
    فيه بترتيبها، كل منها (لفظه في النص، ما يُعرض).

    يعيد [{text, title, page}].
    """
    starts, parts, at = [], [], 0
    for row in rows:
        starts.append(at)
        parts.append(row['text'].strip())
        at += len(parts[-1]) + 1
    text = ' '.join(parts)
    if not text:
        return []

    marks = {0: ''}
    for start, part, row in zip(starts, parts, rows):
        after = 0
        for heading, title in titles.get(row['id'], ()):
            after = _heading_offset(part, heading, after)
            marks[start + after] = title
            after += 1
    chapters = sorted(marks)

    chunks = []
    pending = 0  # بداية عنوان قصير بلا نص، يُضم إلى ما بعده.
    for begin, end in zip(chapters, chapters[1:] + [len(text)]):
        if letters(text[pending:end]) < SHORT and end < len(text):
            continue
        for a, b in _pack(text, pending, end):
            chunks.append((a, b, marks[begin]))
        pending = end

    # ذيل قصير في آخر الكتاب أو الباب يلحق بما قبله.
    joined = []
    for a, b, title in chunks:
        if joined and letters(text[a:b]) < SHORT:
            joined[-1] = (joined[-1][0], b, joined[-1][2])
        else:
            joined.append((a, b, title))
    return [
        {'text': text[a:b].strip(), 'title': title, 'page': rows[bisect.bisect_right(starts, a) - 1]['page']}
        for a, b, title in joined
    ]


def _heading_offset(text, heading, after):
    """موضع العنوان في الصف بعد الموضع after."""
    words = [w for w in map(_bare, heading.split()) if w]
    spots = [(m.start(), word) for m in re.finditer(r'\S+', text) if m.start() >= after and (word := _bare(m[0]))]
    for size in dict.fromkeys((len(words), 5, 3, 2)):
        want = words[:size]
        found = [at for i, (at, _) in enumerate(spots) if want and [w for _, w in spots[i:i + len(want)]] == want]
        # بداية الفقرة أولى من ذكر العنوان في أثناء الكلام.
        for at in found:
            if at == 0 or text[at] == '[' or text[:at].rstrip(' [(﴿*').endswith('\n'):
                return at
        if found and size > 2:
            return found[0]
    # عنوان من وضع المحقق لا يرد في النص: أول فقرة جديدة.
    paragraph = text.find('\n', after)
    return after if paragraph < 0 else paragraph + 1


def _bare(word):
    return re.sub('[^\u0620-\u064A0-9٠-٩]', '', unify(word))


def _pack(text, begin, end):
    """يجمع الجمل حتى TARGET، ولا يتجاوز CAP."""
    out, start, size = [], begin, 0
    for a, b in _pieces(text, begin, end, (SENTENCE_END, CLAUSE_END, SPACE)):
        n = letters(text[a:b])
        if size and size + n > CAP:
            out.append((start, a))
            start, size = a, 0
        size += n
        if size >= TARGET:
            out.append((start, b))
            start, size = b, 0
    if start < end:
        # بقية قصيرة تُضم إلى ما قبلها إن اتسع.
        if out and size < TARGET // 4 and letters(text[out[-1][0]:end]) <= CAP:
            out[-1] = (out[-1][0], end)
        else:
            out.append((start, end))
    return out


def _pieces(text, begin, end, rules):
    """الجمل، وما تجاوز CAP منها يُقطع عند الفواصل ثم عند الكلمات."""
    if not rules:
        yield begin, end
        return
    cuts = [begin, *(m.end() for m in rules[0].finditer(text, begin, end)), end]
    for a, b in zip(cuts, cuts[1:]):
        if a < b:
            if letters(text[a:b]) > CAP:
                yield from _pieces(text, a, b, rules[1:])
            else:
                yield a, b
