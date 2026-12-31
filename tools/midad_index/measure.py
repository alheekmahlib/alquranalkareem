"""يقيس جودة البحث في الملفات النهائية بنموذج التطبيق نفسه.

    python measure.py                 كل الأقسام، بالمعيارين
    python measure.py --gate          يفشل إن نقصت النتيجة عن شرط القبول

مجموعات الأسئلة: tuned122 ضُبط عليها بحث الكلمات قديمًا، held24 محجوبة، new_dev
للضبط، new_test للاختبار ولا يُضبط عليها شيء.
"""
import collections
import json
import pathlib
import re
import sys

from section import Section, open_section
from stem import unify

HERE = pathlib.Path(__file__).parent
GATE = {'tuned122': 117, 'held24': 23, 'new_test': 40}
OUT_OF_SCOPE = [
    'كيف أصلح إطار السيارة المثقوب؟', 'ما أفضل هاتف محمول هذا العام؟', 'كم سعر الذهب اليوم؟', 'طريقة تحضير البيتزا في المنزل',
    'من فاز بكأس العالم الأخيرة؟', 'كيف أتعلم البرمجة بلغة بايثون؟', 'ما أعراض نقص فيتامين د؟', 'كيف أخفض وزني بسرعة؟',
    'ما عاصمة أستراليا؟', 'شرح قانون نيوتن الثاني', 'أسرع طريق إلى المطار', 'كيف أكتب سيرة ذاتية للوظيفة؟',
    'ما الفرق بين الواي فاي والبلوتوث؟', 'حل معادلة من الدرجة الثانية', 'أفضل أفلام السنة', 'كيف أربي قطة صغيرة؟',
    'ما حالة الطقس غدا؟', 'كيف أفتح متجرا إلكترونيا؟', 'من مخترع المصباح الكهربائي؟', 'ما هي العملات الرقمية؟',
]


def spelling(text):
    return unify(text).replace('ة', 'ه')


def flat(text):
    return re.sub(r'\s+', ' ', re.sub('[^\u0621-\u064a ]', ' ', spelling(text)))


def answers(question, text, strict):
    rule = question.get('strict', question['answer']) if strict else question['answer']
    return bool(re.search(spelling(rule), flat(text)))


def threshold(scores, keep=0.98):
    """أعلى حد يُبقي هذه النسبة من الأسئلة."""
    scores = sorted(scores)
    return scores[int(len(scores) * (1 - keep) + 1e-9)]


def first_hit(question, texts, strict):
    return next((n for n, t in enumerate(texts, 1) if answers(question, t, strict)), 0)


def report(name, hits):
    cells = []
    for group in ('tuned122', 'held24', 'new_dev', 'new_test'):
        ranks = hits[group]
        top = [sum(0 < r <= k for r in ranks) for k in (1, 5, 10, 20)]
        cells.append(f"{group} {'/'.join(map(str, top))} من {len(ranks)}")
    print(f'{name:22}', ' | '.join(cells), flush=True)


def covers(reference, gold):
    """هل في النص تفسير آية من الجواب؟ المرجع «سورة:آية» أو «سورة:أولى-أخيرة»."""
    surah, _, ayahs = reference.partition(':')
    first, _, last = ayahs.partition('-')
    return any(surah == s and int(first) <= int(a) <= int(last or first) for s, a in (g.split(':') for g in gold))


def tafsir_ranks(section, questions, vectors):
    """ترتيب أول نص عن آية الجواب لكل سؤال، أو 0، ودرجة أقرب نص."""
    ranks, best = [], []
    for q, vector in zip(questions, vectors):
        found = section.search(q['question'], vector)
        best.append(max(score for _, score in found))
        ranks.append(next((n for n, (i, _) in enumerate(found[:20], 1) if covers(section.passage(i)['reference'], q['gold'])), 0))
    return ranks, best


def main(gate):
    from build_model import OUT, Onnx

    encode = Onnx()
    questions = json.loads((HERE / 'questions/questions.json').read_text('utf8'))
    hits = {strict: collections.defaultdict(lambda: collections.defaultdict(list)) for strict in (False, True)}
    best = []
    for name in ('aqeedah', 'hadith', 'fiqh', 'seerah'):
        section = Section(open_section(OUT / f'{name}.sqlite'))
        for q in (q for q in questions if q['section'] == name):
            found = section.search(q['question'], encode(q['question']))
            best.append(max(score for _, score in found))
            texts = [section.passage(i)['body'] for i, _ in found[:20]]
            for strict in hits:
                rank = first_hit(q, texts, strict)
                hits[strict]['الكل'][q['set']].append(rank)
                hits[strict][name][q['set']].append(rank)
    for strict, groups in hits.items():
        print('\nالمعيار', 'الضيق' if strict else 'الأصلي', '(ضمن 1/5/10/20)')
        for name, found in groups.items():
            report(name, found)

    tafsir = []
    section = Section(open_section(OUT / 'quran_tafsir.sqlite'))
    print('\nالتفسير (ضمن 1/5/10/20)')
    for file, label in (('tafsir', 'للضبط'), ('tafsir_new', 'الجديدة')):
        group = json.loads((HERE / f'questions/{file}.json').read_text('utf8'))
        ranks, near = tafsir_ranks(section, group, [encode(q['question']) for q in group])
        print(label, '/'.join(str(sum(0 < r <= k for r in ranks)) for k in (1, 5, 10, 20)), 'من', len(ranks))
        tafsir += group
        best += near

    names = ('quran_tafsir', 'aqeedah', 'hadith', 'fiqh', 'seerah')
    sections = [Section(open_section(OUT / f'{n}.sqlite')) for n in names]
    asked = [(q['section'], q['question']) for q in questions] + [('quran_tafsir', q['question']) for q in tafsir]
    places = collections.Counter()
    for name, question in asked:
        vector = encode(question)
        scores = {n: s.meaning(vector)[0][1] for n, s in zip(names, sections)}
        places[sum(score > scores[name] for score in scores.values()) + 1] += 1
    print('موضع قسم السؤال بين الأقسام الخمسة:', dict(sorted(places.items())))

    limit = threshold(best)
    outside = [max(s.meaning(v)[0][1] for s in sections) for v in map(encode, OUT_OF_SCOPE)]
    print(f'\nحد الصلة {limit:.3f}: يُبقي {sum(b >= limit for b in best)} من {len(best)}، ويردّ {sum(o < limit for o in outside)} من {len(outside)} خارج الموضوع')
    if gate:
        got = {g: sum(0 < r <= 5 for r in hits[False]['الكل'][g]) for g in GATE}
        low = {g: n for g, n in got.items() if n < GATE[g]}
        if low:
            raise SystemExit(f'دون شرط القبول: {low}')
        print('شرط القبول متحقق', got)


if __name__ == '__main__':
    main('--gate' in sys.argv)
