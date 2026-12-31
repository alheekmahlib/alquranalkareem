part of '../ai_search.dart';

/// كلمات البحث: تُشتق من السؤال بالطريقة نفسها التي اشتُقت بها من النصوص.
///
/// نقل حرفي لـ `tools/midad_index/stem.py`، ويختبرهما ملف الحالات نفسه. أي تعديل
/// هنا يستلزم تعديله وإعادة بناء الأقسام.
abstract final class ArabicStemmer {
  static const _minStem = 3;
  static const _prefixes = [
    'وال',
    'فال',
    'بال',
    'كال',
    'ولل',
    'فلل',
    'لل',
    'ال',
  ];
  static const _suffixes = [
    'هما',
    'كما',
    'تين',
    'تان',
    'ها',
    'هم',
    'هن',
    'كم',
    'نا',
    'ات',
    'ون',
    'ين',
    'ان',
    'ه',
    'ي',
    'ك',
  ];

  static final _marks = RegExp(
    '[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06DC\u06DF-\u06E8\u06EA-\u06ED\u0640]',
  );
  static final _alef = RegExp('[\u0622\u0623\u0625\u0671]');
  static final _spaces = RegExp(r'\s+');
  static final _ligatures = RegExp('[\uFDF0-\uFDFF\uFD40-\uFD4F]');
  static final _word = RegExp('[\u0620-\u064A]{2,}|[0-9]+');
  static final _notWord = RegExp('[^\u0620-\u064A0-9]+');
  static final _article = RegExp('^ال');
  static final _honorifics = RegExp(
    'صلي الله عليه (?:واله )?(?:وصحبه )?وسلم'
    '|عليه (?:الصلاه والسلام|الصلاة والسلام|السلام)'
    '|رضي الله (?:عنه|عنها|عنهم|عنهما)'
    r'|(?<=رسول) الله(?= |$)',
  );
  static final _notTaa = RegExp(r'(?:والد|ابو|يد|رجل|عين|عل|ال|ف)يه$');

  static String normalize(String text) => text
      .replaceAll(_marks, '')
      .replaceAll(_alef, 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ء', '')
      .replaceAll(_spaces, ' ')
      .trim();

  static String unify(String text) => normalize(
    text.replaceAll(_ligatures, ' '),
  ).replaceAll('ؤ', 'و').replaceAll('ئ', 'ي');

  /// يزيل «ال» وما يلتصق بها ثم الضمائر وعلامات الجمع، ولا يستخرج الجذر.
  static String stem(String word) {
    var out = word;
    // «والد» كلمة، لا «وال» + «د».
    final isFather = out.startsWith('والد');
    final prefix = isFather
        ? null
        : _prefixes.firstWhereOrNull(
            (p) => out.startsWith(p) && out.length - p.length >= _minStem,
          );
    if (prefix != null) {
      out = out.substring(prefix.length);
    } else if ((out.startsWith('و') || out.startsWith('ف')) &&
        !isFather &&
        out.length > _minStem + 1) {
      out = out.substring(1);
    }
    // تجريد «الصدقة» يساوي «الصدق»، وهما كلمتان.
    if (out.startsWith('صدقة') || out.startsWith('صدقات')) return 'صدقه';
    if (out.endsWith('ة')) return out.substring(0, out.length - 1);
    for (var i = 0; i < 2; i++) {
      // «ان» من أصل الكلمة غالبًا في القصير: إيمان، أركان، زمان.
      final suffix = _suffixes.firstWhereOrNull(
        (s) =>
            out.endsWith(s) &&
            out.length - s.length >= (s == 'ان' ? 4 : _minStem),
      );
      if (suffix == null) break;
      out = out.substring(0, out.length - suffix.length);
    }
    return out;
  }

  static List<String> tokens(String text) => [
    for (final match in _word.allMatches(unify(text))) stem(match[0]!),
  ];

  /// كلمات السؤال المهمة مجرّدة بلا تكرار. إن كانت كلها عامة أُبقيت كلها.
  static List<String> queryTerms(String question) {
    final text = unify(
      question,
    ).replaceAll(_notWord, ' ').replaceAll(_honorifics, ' ');
    final words = [for (final match in _word.allMatches(text)) match[0]!];
    final useful = [
      for (final word in words)
        if (!_isIn(_stopWords, word)) word,
    ];
    final chosen = _without(_prophetWords, _without(_broadWords, useful));
    return {
      for (final word in chosen.isEmpty ? words : chosen) stem(_withTaa(word)),
    }.take(8).toList();
  }

  /// الكلمة ومعها ما يقوم مقامها.
  static List<String> expand(String term) => {
    term,
    for (final group in _synonyms)
      if (group.contains(term)) ...group,
  }.toList();

  /// كثيرًا ما تُكتب التاء المربوطة هاءً في الأسئلة: «النيه»، «الجاريه».
  static String _withTaa(String word) =>
      word.endsWith('يه') && !_notTaa.hasMatch(word)
      ? '${word.substring(0, word.length - 1)}ة'
      : word;

  static bool _isIn(Set<String> words, String word) =>
      words.contains(word) || words.contains(word.replaceFirst(_article, ''));

  static List<String> _without(Set<String> words, List<String> terms) {
    final rest = [
      for (final term in terms)
        if (!_isIn(words, term)) term,
    ];
    return rest.length > 1 ? rest : terms;
  }

  static final _stopWords = {
    for (final word
        in 'ما ماذا هل في من الى على عن مع هذا هذه ذلك تلك التي الذي الذين ان انه اذا ثم او كم كيف اين متى لماذا هو هي '
                'كان كانت حدث حدثني اخبرني اذكر اريد صف بين كل بعض حكم احكام معني تفسير دليل حديث احاديث ورد يجوز قصة خبر '
                'المقصود الفرق تكون تم عند قال لا ولا لم قد يا اي اية ايات لي لنا ادلة متعلقة قولكم رايكم هن هم عدد سبب اسباب'
            .split(' ')) ...[unify(word), stem(unify(word))],
  };

  /// تصف السؤال ولا تحدد موضوعه. تُهمل إن بقي في السؤال كلمتان غيرها على الأقل.
  static const _broadWords = {
    'فضل',
    'فضائل',
    'فضايل',
    'فضيلة',
    'اهمية',
    'انواع',
    'اقسام',
    'تعريف',
    'بنود',
    'نقاط',
    'احداث',
    'نبذة',
    'ملخص',
  };

  /// في كل قطعة من السيرة تقريبًا، فلا تميز سؤالًا من غيره.
  static const _prophetWords = {'نبي', 'رسول', 'محمد', 'نبينا'};

  /// ألفاظ للمعنى نفسه، اعتمدها صاحب التطبيق. تغيّر ما يُعرض من نصوص، فلا
  /// يُضاف إليها دون مراجعة شرعية.
  static final _synonyms = [
    for (final group in const [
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
    ])
      {for (final word in group.split(' ')) stem(unify(word))},
  ];
}
