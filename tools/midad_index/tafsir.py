"""نصوص قسم التفسير: القرآن، وستة تفاسير مقسمة على الآيات.

MIDAD_TAFSIR: مجلد فيه ملفات إصدار tafsir_and_translate من Islamic_database، ومن حزمة
quran_library ملفا saadi.json.gz وquranV4.json.gz.
"""
import gzip
import json
import re

from chunking import chunk_book, letters
from library import _plain

AYAH_BOOK = 'القرآن الكريم'
BOOKS = [
    ('saadi', 'تفسير السعدي', 'عبد الرحمن السعدي'),
    ('ibnkatheer', 'تفسير ابن كثير', 'ابن كثير'),
    ('baghawy', 'تفسير البغوي', 'البغوي'),
    ('tabari', 'تفسير الطبري', 'ابن جرير الطبري'),
    ('qurtubi', 'تفسير القرطبي', 'القرطبي'),
    ('adwa-al-bayan', 'أضواء البيان', 'محمد الأمين الشنقيطي'),
]
# دونها ليس في النص تفسير يُقرأ وحده، مثل «تقدم تفسير هذه الآية».
SHORTEST = 40
AYAH_WORDS = 30
PAGE_MARK = re.compile(r'\(p-[0-9٠-٩]+\)')


def load_tafsir(folder):
    ayahs = _ayahs(folder)
    out = ayah_passages(ayahs)
    for name, book, author in BOOKS:
        texts = _texts(_read(folder, name))
        if set(texts) != set(ayahs):
            raise SystemExit(f'آيات {book} لا تطابق آيات المصحف')
        out += tafsir_passages(book, author, texts, ayahs)
    return out


def ayah_passages(ayahs):
    """الآية تُعرض برسم المصحف، ويُبحث فيها بالرسم الإملائي."""
    return [
        {'book': AYAH_BOOK, 'author': '', 'matn': 0, 'origin': None, 'text': ayah['text'], 'search': ayah['plain'],
         'title': _title(ayah['surah'], number, number), 'context': f"سورة {ayah['surah']}", 'page': f'{surah}:{number}'}
        for (surah, number), ayah in ayahs.items()
    ]


def tafsir_passages(book, author, texts, ayahs):
    """texts: (السورة، الآية) ← التفسير. النص المكرر على آيات متتابعة يُذكر مرة لها كلها."""
    groups = []
    for (surah, number), text in sorted(texts.items()):
        last = groups[-1] if groups else None
        if last and last[0] == surah and last[2] == number - 1 and last[3] == text:
            last[2] = number
        else:
            groups.append([surah, number, number, text])
    out = []
    for surah, first, last, text in groups:
        if letters(text) < SHORTEST:
            continue
        name = ayahs[surah, first]['surah']
        words = ' '.join(ayahs[surah, n]['plain'] for n in range(first, last + 1)).split()
        shared = {
            'book': book, 'author': author, 'matn': 0, 'origin': None,
            'title': _title(name, first, last),
            'context': f"سورة {name}. {' '.join(words[:AYAH_WORDS])}",
            'page': f'{surah}:{first}' + (f'-{last}' if last > first else ''),
        }
        out += [{**shared, 'text': chunk['text']} for chunk in chunk_book([{'id': 0, 'text': text, 'page': ''}], {})]
    return out


def plain_html(text):
    return _plain(PAGE_MARK.sub(' ', text))


def _title(surah, first, last):
    return f'سورة {surah} ‹ ' + (f'الآية {first}' if first == last else f'الآيات {first}–{last}')


def _read(folder, name):
    with gzip.open(folder / f'{name}.json.gz') as file:
        return json.load(file)


def _texts(book):
    if isinstance(book, list):
        return {(r['sura'], r['aya']): r['text'].strip() for r in book}
    # النص مع أول آياته، وبقيتها تشير إليها.
    return {tuple(map(int, key.split(':'))): plain_html(book[value if isinstance(value, str) else key]['text'])
            for key, value in book.items()}


def _ayahs(folder):
    out = {}
    for surah in _read(folder, 'quranV4')['data']['surahs']:
        for ayah in surah['ayahs']:
            out[surah['number'], ayah['numberInSurah']] = {
                'surah': SURAHS[surah['number'] - 1], 'text': ayah['text'], 'plain': ayah['aya_text_emlaey'],
            }
    return out


SURAHS = """الفاتحة البقرة آل_عمران النساء المائدة الأنعام الأعراف الأنفال التوبة يونس هود يوسف الرعد إبراهيم الحجر النحل
الإسراء الكهف مريم طه الأنبياء الحج المؤمنون النور الفرقان الشعراء النمل القصص العنكبوت الروم لقمان السجدة الأحزاب سبأ
فاطر يس الصافات ص الزمر غافر فصلت الشورى الزخرف الدخان الجاثية الأحقاف محمد الفتح الحجرات ق الذاريات الطور النجم القمر
الرحمن الواقعة الحديد المجادلة الحشر الممتحنة الصف الجمعة المنافقون التغابن الطلاق التحريم الملك القلم الحاقة المعارج نوح
الجن المزمل المدثر القيامة الإنسان المرسلات النبأ النازعات عبس التكوير الانفطار المطففين الانشقاق البروج الطارق الأعلى
الغاشية الفجر البلد الشمس الليل الضحى الشرح التين العلق القدر البينة الزلزلة العاديات القارعة التكاثر العصر الهمزة الفيل
قريش الماعون الكوثر الكافرون النصر المسد الإخلاص الفلق الناس""".replace('\n', ' ').split(' ')
SURAHS = [name.replace('_', ' ') for name in SURAHS]
