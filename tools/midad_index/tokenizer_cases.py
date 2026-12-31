"""يكتب tests/data/tokenizer_cases.json: أسئلة ونصوص ورموزها من المحلل الأصلي.

محلل التطبيق بـ Dart يجب أن يعطيها كلها، والبادئة منها: قصّها من المفردات أو
اختلافها يفسد البحث بلا رسالة خطأ.
"""
import json
import pathlib

import model
from embed import WORK

HERE = pathlib.Path(__file__).parent
SPECIAL = [
    '', ' ', '؟', 'ما حكم ٣ ركعات و۳ و3؟', 'صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ', 'ﷺ', 'ﻣﺎ ﺣﻜﻢ ﺍﻟﺼﻴﺎﻡ', 'الصـــلاة', 'سطر\nثانٍ\r\nثالث',
    'what is zakat? الزكاة', 'رمز 😀 غريب', 'كلمة\u200fبعلامة\u00a0اتجاه', '«قال» (تعالى): {إنا} [الكوثر: ١]…', 'ٱللَّهُ أَكْبَرُ', 'آية وأمّ وإيمان', 'پیغمبر گرامی',
]


def main():
    tok = model.tokenizer(model.fetch(WORK / 'pired'), 1024)
    questions = [q['question'] for q in json.loads((HERE / 'questions/questions.json').read_text('utf8'))]
    stems = json.loads((HERE / 'tests/data/stem_cases.json').read_text('utf8'))
    texts = [t for t, _ in stems['tokens'][-40:]]
    cases = [[t, tok.encode(t).ids] for t in [model.QUERY + q for q in questions] + SPECIAL + texts]
    (HERE / 'tests/data/tokenizer_cases.json').write_text(json.dumps(cases, ensure_ascii=False, separators=(',', ':')), 'utf8')
    print(len(cases), 'حالة')


if __name__ == '__main__':
    main()
