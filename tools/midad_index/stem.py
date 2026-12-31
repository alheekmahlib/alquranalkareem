"""كلمات البحث: تُشتق بالطريقة نفسها من نص القطعة ومن السؤال.

منقول عن src/stem.ts في خادم البحث، ويطابقه حرفيًا (tests/data/stem_cases.json).
نسخة التطبيق بـ Dart تُختبر بالملف نفسه. أي تعديل هنا يستلزم إعادة بناء الأقسام.
"""
import re

MARKS = re.compile('[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06DC\u06DF-\u06E8\u06EA-\u06ED\u0640]')
MIN_STEM = 3
PREFIXES = ['وال', 'فال', 'بال', 'كال', 'ولل', 'فلل', 'لل', 'ال']
SUFFIXES = ['هما', 'كما', 'تين', 'تان', 'ها', 'هم', 'هن', 'كم', 'نا', 'ات', 'ون', 'ين', 'ان', 'ه', 'ي', 'ك']
WORD = re.compile('[\u0620-\u064A]{2,}|[0-9]+')


def strip_marks(text):
    """النص بلا تشكيل ولا تطويل، ومسافاته مفردة."""
    return re.sub(r'\s+', ' ', MARKS.sub('', text)).strip()


def normalize(text):
    text = re.sub('[\u0622\u0623\u0625\u0671]', 'ا', MARKS.sub('', text))
    return re.sub(r'\s+', ' ', text.replace('ى', 'ي').replace('ء', '')).strip()


def unify(text):
    text = re.sub('[\uFDF0-\uFDFF\uFD40-\uFD4F]', ' ', text)
    return normalize(text).replace('ؤ', 'و').replace('ئ', 'ي')


def stem(word):
    """يزيل «ال» وما يلتصق بها ثم الضمائر وعلامات الجمع، ولا يستخرج الجذر."""
    out = word
    # «والد» كلمة، لا «وال» + «د».
    father = out.startswith('والد')
    prefix = None if father else next((p for p in PREFIXES if out.startswith(p) and len(out) - len(p) >= MIN_STEM), None)
    if prefix:
        out = out[len(prefix):]
    elif out[:1] in ('و', 'ف') and not father and len(out) > MIN_STEM + 1:
        out = out[1:]
    # تجريد «الصدقة» يساوي «الصدق»، وهما كلمتان.
    if out.startswith(('صدقة', 'صدقات')):
        return 'صدقه'
    if out.endswith('ة'):
        return out[:-1]
    for _ in range(2):
        # «ان» من أصل الكلمة غالبًا في القصير: إيمان، أركان، زمان.
        suffix = next((s for s in SUFFIXES if out.endswith(s) and len(out) - len(s) >= (4 if s == 'ان' else MIN_STEM)), None)
        if not suffix:
            break
        out = out[:-len(suffix)]
    return out


def search_tokens(text):
    return [stem(w) for w in WORD.findall(unify(text))]


VOLUME_PAGE = re.compile(r'[0-9٠-٩]+\s*/\s*[0-9٠-٩]+')
CITATION = re.compile('اخرجه|رواه|في:? باب|من كتاب|انظر|سقط من|في الاصل')


def is_footnotes(text):
    """قطعة أغلبها تخريج وحواشٍ: «صحيح مسلم ١/ ٤٧٩. وأبو داود، في: باب…»."""
    pages = len(VOLUME_PAGE.findall(text))
    return pages >= 2 and (pages >= 4 or pages + len(CITATION.findall(normalize(text))) >= 5)


def is_contents(text):
    """«النبوة ٤٥ المولد ٤٥ في بني سعد ٤٦»: فهرس موضوعات، عناوين بلا نص."""
    return len(re.findall('[\u0621-\u0652]\\s+[0-9٠-٩]{1,3}(?=\\s+[\u0621-\u064A])', text)) >= 6


STOP_WORDS = {
    form
    for w in (
        'ما ماذا هل في من الى على عن مع هذا هذه ذلك تلك التي الذي الذين ان انه اذا ثم او كم كيف اين متى لماذا هو هي '
        'كان كانت حدث حدثني اخبرني اذكر اريد صف بين كل بعض حكم احكام معني تفسير دليل حديث احاديث ورد يجوز قصة خبر '
        'المقصود الفرق تكون تم عند قال لا ولا لم قد يا اي اية ايات لي لنا ادلة متعلقة قولكم رايكم هن هم عدد سبب اسباب'
    ).split()
    for form in (unify(w), stem(unify(w)))
}
# تصف السؤال ولا تحدد موضوعه. تُهمل إن بقي في السؤال كلمتان غيرها على الأقل.
BROAD_WORDS = {'فضل', 'فضائل', 'فضايل', 'فضيلة', 'اهمية', 'انواع', 'اقسام', 'تعريف', 'بنود', 'نقاط', 'احداث', 'نبذة', 'ملخص'}
# في كل قطعة من السيرة تقريبًا، فلا تميز سؤالًا من غيره.
PROPHET_WORDS = {'نبي', 'رسول', 'محمد', 'نبينا'}
HONORIFICS = re.compile(
    'صلي الله عليه (?:واله )?(?:وصحبه )?وسلم|عليه (?:الصلاه والسلام|الصلاة والسلام|السلام)'
    '|رضي الله (?:عنه|عنها|عنهم|عنهما)|(?<=رسول) الله(?= |$)'
)


def _with_taa(word):
    """كثيرًا ما تُكتب التاء المربوطة هاءً في الأسئلة: «النيه»، «الجاريه»."""
    if word.endswith('يه') and not re.search('(?:والد|ابو|يد|رجل|عين|عل|ال|ف)يه$', word):
        return word[:-1] + 'ة'
    return word


def _is_in(words, word):
    return word in words or re.sub('^ال', '', word) in words


def _without(words, terms):
    rest = [w for w in terms if not _is_in(words, w)]
    return rest if len(rest) > 1 else terms


def query_terms(query):
    """كلمات السؤال المهمة مجرّدة بلا تكرار. إن كانت كلها عامة أُبقيت كلها."""
    words = WORD.findall(HONORIFICS.sub(' ', re.sub('[^\u0620-\u064A0-9]+', ' ', unify(query))))
    useful = [w for w in words if not _is_in(STOP_WORDS, w)]
    chosen = _without(PROPHET_WORDS, _without(BROAD_WORDS, useful))
    return list(dict.fromkeys(stem(_with_taa(w)) for w in chosen or words))[:8]


# ألفاظ يستعملها الناس والكتب للمعنى نفسه. كل مجموعة تُراجَع شرعيًا لأنها تغيّر ما
# يُعرض من نصوص.
SYNONYMS = [
    list(dict.fromkeys(stem(unify(w)) for w in group.split()))
    for group in (
        'صيام صوم صائم',
        'مبطلات مفسدات نواقض يبطل يفسد ينقض ابطل افسد تبطل',
        'اركان ركن فروض فرايض',
        'زكاة زكوات',
        'مسافر سفر',
        'والدين ابوين',
        'صدقة صدقات',
        'نجس نجاسة نجاسات',
        'طلاق مطلقة طلق',
        'زواج نكاح',
        'زوجات ازواج',
        'ربا ربوي',
        'خمر مسكر',
        'ميراث مواريث ارث',
        'اضحية اضاحي ضحايا',
        'شفاعة يشفع شفيع',
        'استواء استوي',
        'الوهية الهية',
        'هجرة هاجر مهاجر',
        'نبي رسول',
        'وفاة وفاته توفي',
        'مولد ولد مولده',
        'غزوة غزاة مغازي وقعة معركة',
        'فتح فتحت',
        'اسلام اسلم',
        'حصار مقاطعة',
        'خندق احزاب',
        'اسراء اسري معراج',
        'نية نيات',
        'جورب جوارب جوربين',
        'جار جوار جيران',
        'صلاة صلوات',
        'توبة اتوب يتوب تاب توبوا تايب',
        'ذنب ذنوب',
        'استغفار استغفر يستغفر استغفروا',
    )
]


def expand_term(term):
    """الكلمة ومعها ما يقوم مقامها."""
    return list(dict.fromkeys([term, *(w for g in SYNONYMS if term in g for w in g)]))
