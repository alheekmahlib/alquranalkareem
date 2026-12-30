part of '../ai_search.dart';

/// طلب نص آية بعينها أو تفسيرها، فُهم من صيغة السؤال دون نموذج.
///
/// لا يُفهم السؤال هنا إلا إن عُرفت **كل كلماته**: أي كلمة أخرى قد تغيّر
/// المطلوب («وعلاقتها بالمهر»)، فتعيد [tryParse] null ويذهب إلى النموذج.
/// الحالات المتفق عليها في `test/fixtures/midad/direct_questions.json`.
class DirectQuestion {
  const DirectQuestion._({
    required this.surah,
    required this.ayah,
    this.isTafsir = false,
    this.sources = const [],
  });

  /// رمز التفسير على الخادم إن لم يُسمَّ تفسير.
  static const defaultSource = 'saadi';

  final int surah;
  final int ayah;
  final bool isTafsir;

  /// رموز التفاسير المذكورة في السؤال.
  final List<String> sources;

  int get ayahCount => _ayahCounts[surah - 1];
  String get surahName => _surahNames[surah - 1];

  /// «الآية 200 من النساء»: السورة 176 آية.
  bool get isOutOfRange => ayah > ayahCount;

  static DirectQuestion? tryParse(String question) =>
      _DirectQuestionParser(question).parse();
}

class _DirectQuestionParser {
  _DirectQuestionParser(String question) : _words = _split(question);

  final List<String> _words;
  int _at = 0;
  int? _surah;
  int? _ayah;
  bool _isLastAyah = false;
  bool _isTafsir = false;

  /// ذُكرت آيتان أو سورتان مختلفتان.
  bool _conflict = false;
  final _sources = <String>[];

  static String _normalize(String text) => text
      .replaceAll(RegExp('[\u0610-\u061A\u0640\u064B-\u065F\u0670]'), '')
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ئ', 'ي')
      .replaceAll('ؤ', 'و')
      .replaceAll('ة', 'ه')
      .replaceAllMapped(
        RegExp('[٠-٩۰-۹]'),
        (m) => '${(m[0]!.codeUnitAt(0) & 0xF)}',
      );

  static List<String> _split(String question) {
    // نص بين علامتي اقتباس جزءٌ من آية يُبحث عنه، لا رقمها.
    if (question.contains(RegExp('[«»"“”{}﴿﴾]'))) return const [];
    return _normalize(question)
        .replaceAll(_courtesies, ' ')
        // 2:255 موضع كامل، و«البقرة:255» اسم ورقم.
        .replaceAllMapped(
          RegExp(r'(?<!\d)(\d{1,3})\s*[:/]\s*(\d{1,3})(?!\d)'),
          (m) => ' سوره ${m[1]} ايه ${m[2]} ',
        )
        .replaceAllMapped(RegExp(r'\d+'), (m) => ' ${m[0]} ')
        .split(RegExp(r'[^\u0621-\u064A0-9]+'))
        .where((word) => word.isNotEmpty)
        .toList();
  }

  static final _courtesies = RegExp(
    r'السلام عليكم(?: ورحمه الله)?(?: وبركاته)?|لو سمحت|من فضلك|'
    r'جزا(?:ك|كم) الله خيرا|بارك الله فيك(?:م)?|رحم(?:ه|هم|هما) الله',
  );

  DirectQuestion? parse() {
    if (_words.isEmpty || _words.length > 25) return null;
    while (_at < _words.length) {
      final understood =
          _readAyah() ||
          _readSurah() ||
          _readSource() ||
          _readRequest() ||
          _skip(_neutral);
      if (!understood || _conflict) return null;
    }
    final surah = _surah;
    if (surah == null) return null;
    final ayah = _isLastAyah ? _ayahCounts[surah - 1] : _ayah;
    if (ayah == null || ayah < 1) return null;
    return DirectQuestion._(
      surah: surah,
      ayah: ayah,
      isTafsir: _isTafsir || _sources.isNotEmpty,
      sources: List.unmodifiable(_sources),
    );
  }

  // ─── القراءة: تتقدّم كل دالة في الكلمات إن فهمت، وإلا أعادت false ───

  String _peek([int offset = 0]) =>
      _at + offset < _words.length ? _words[_at + offset] : '';

  bool _skip(Set<String> words) {
    if (!words.contains(_peek())) return false;
    _at++;
    return true;
  }

  /// «الآية الرابعة»، «آية رقم 4»، «لآخر آية»، «آية الكرسي»، «آية النساء 4».
  bool _readAyah() {
    if (_peek(1) == 'ايه' && _firstOrLast.contains(_peek())) {
      final isLast = _peek().endsWith('اخر');
      _at += 2;
      if (isLast) {
        _setLastAyah();
      } else {
        _setAyah(1);
      }
      return true;
    }
    // «آية ثانية» تعني آية أخرى؛ الرقم بالكلمات يلزمه «الآية» أو «رقم».
    final isDefinite = _definiteAyah.contains(_peek());
    if (!isDefinite && !_indefiniteAyah.contains(_peek())) return false;
    _at++;
    final isNumbered = _skip(const {'رقم'});
    if (_readNumber(inWords: isDefinite || isNumbered) case final int number) {
      _setAyah(number);
      return true;
    }
    if (isNumbered) return false;
    if (isDefinite && _skip(const {'الاخيره'})) {
      _setLastAyah();
      return true;
    }
    if (!_isNumber(_peek(1))) {
      if (_famousAyahs[_peek()] case (final int surah, final int ayah)) {
        _at++;
        _setSurah(surah);
        _setAyah(ayah);
        return true;
      }
      return false;
    }
    return _readSurah() && _ayah != null;
  }

  /// «سورة النساء»، «السورة الرابعة»، ثم رقم الآية إن تلا الاسم مباشرة.
  bool _readSurah() {
    final isDefinite = _definiteSurah.contains(_peek());
    final hasWord = isDefinite || _indefiniteSurah.contains(_peek());
    if (hasWord) {
      _at++;
      final isNumbered = _skip(const {'رقم'});
      if (_readNumber(inWords: isDefinite || isNumbered)
          case final int number) {
        if (number < 1 || number > _surahNames.length) return false;
        _setSurah(number);
        return true;
      }
    }
    for (final (name, length) in [
      ('${_peek()} ${_peek(1)}', 2),
      (_peek(), 1),
    ]) {
      final surah =
          _surahIndex[name] ?? (hasWord ? _surahIndex['ال$name'] : null);
      if (surah == null || (!hasWord && _needsSurahWord.contains(surah))) {
        continue;
      }
      _at += length;
      _setSurah(surah);
      if (_isNumber(_peek())) _setAyah(int.parse(_words[_at++]));
      return true;
    }
    return false;
  }

  /// «الطبري»، «لابن كثير»، «الطبري والقرطبي».
  bool _readSource() {
    for (final (name, length) in [
      ('${_peek()} ${_peek(1)}', 2),
      (_peek(), 1),
    ]) {
      final isJoined = name.startsWith('و');
      final slug =
          _tafsirNames[name] ??
          _tafsirNames[name.replaceFirst(RegExp('^[وبل]'), '')] ??
          _tafsirNames[name.replaceFirst(RegExp('^لل'), 'ال')];
      if (slug == null) continue;
      // اسمان بلا عطف كتابٌ واحد لا نعرفه، مثل «المختصر لابن كثير».
      if (_sources.isNotEmpty && !isJoined) return false;
      _at += length;
      if (!_sources.contains(slug)) _sources.add(slug);
      return true;
    }
    return false;
  }

  /// «فسّر»، «ماذا قال الطبري في».
  bool _readRequest() {
    if (_skip(_tafsirWords)) return _isTafsir = true;
    final start = _at;
    _skip(const {'ماذا', 'ما'});
    if (_skip(const {'قال', 'يقول', 'ذكر'})) {
      _skip(const {'الامام', 'الشيخ'});
      if (_readSource()) return true;
    }
    _at = start;
    return false;
  }

  void _setSurah(int value) {
    if (_surah != null && _surah != value) _conflict = true;
    _surah = value;
  }

  void _setAyah(int value) {
    if (_isLastAyah || (_ayah != null && _ayah != value)) _conflict = true;
    _ayah = value;
  }

  void _setLastAyah() {
    if (_ayah != null) _conflict = true;
    _isLastAyah = true;
  }

  static bool _isNumber(String word) => RegExp(r'^\d+$').hasMatch(word);

  /// رقم مكتوب بالأرقام، أو بالكلمات إن سمح [inWords]: «الثانية عشرة»،
  /// «الخامسة والخمسون بعد المئتين»، «مئتان وخمسة وخمسون».
  int? _readNumber({required bool inWords}) {
    if (_isNumber(_peek())) return int.tryParse(_words[_at++]);
    if (!inWords) return null;
    var units = 0, tens = 0, hundreds = 0;
    while (true) {
      final isFirst = units + tens + hundreds == 0;
      if (units.clamp(1, 9) == units && tens == 0 && _skip(_ten)) {
        tens = 10;
        continue;
      }
      if (!isFirst && hundreds == 0 && _peek() == 'بعد') {
        hundreds = _hundreds[_peek(1)] ?? 0;
        if (hundreds == 0) break;
        _at += 2;
        continue;
      }
      final word = _peek();
      // ما بعد أول كلمة معطوف عليها.
      if (!isFirst && !word.startsWith('و')) break;
      final part = isFirst ? word : word.substring(1);
      if (units == 0 && tens == 0 && _units.containsKey(part)) {
        units = _units[part]!;
      } else if (tens == 0 && units != 10 && _tens.containsKey(part)) {
        tens = _tens[part]!;
      } else if (isFirst && _hundreds.containsKey(part)) {
        hundreds = _hundreds[part]!;
      } else {
        break;
      }
      _at++;
    }
    final number = units + tens + hundreds;
    return number == 0 ? null : number;
  }

  // ─── المفردات (بعد _normalize) ───────────────────────────────────

  static Set<String> _set(String words) => words.split(' ').toSet();

  static final _neutral = _set(
    'ما هو هي من في لي نص اقرا اقرء اعرض اعرضي اكتب اذكر اريد هات اعطني '
    'اعطيني ارني اظهر كتاب الامام الشيخ حسب وفق عند القران الكريم الكريمه',
  );
  static final _tafsirWords = _set(
    'تفسير التفسير بتفسير تفسيره فسر فسرلي اشرح شرح معني',
  );
  static const _definiteAyah = {'الايه', 'للايه', 'بالايه'};
  static const _indefiniteAyah = {'ايه', 'لايه'};
  static const _definiteSurah = {'السوره', 'للسوره'};
  static const _indefiniteSurah = {'سوره', 'لسوره', 'بسوره'};
  static const _firstOrLast = {'اول', 'لاول', 'اخر', 'لاخر'};

  /// أسماء أشخاص وحروف: لا تُعدّ سوراً إلا بعد كلمة «سورة».
  static const _needsSurahWord = {
    10, 11, 12, 14, 19, 31, 38, 47, 50, 68, 71, 114, //
  };

  static final Map<String, int> _surahIndex = {
    for (final (index, name) in _surahNames.indexed)
      _normalize(name): index + 1,
    'براءه': 9,
    'بني اسراييل': 17,
    'المومنين': 23,
    'لقمن': 31,
    'الم السجده': 32,
    'ياسين': 36,
    'حم السجده': 41,
    'القتال': 47,
    'المنافقين': 63,
    'تبارك': 67,
    'ن': 68,
    'الدهر': 76,
    'عم': 78,
    'المطففون': 83,
    'الشرح': 94,
    'الانشراح': 94,
    'الزلزال': 99,
    'الكافرين': 109,
    'اللهب': 111,
    'تبت': 111,
  };

  /// آيات اشتهرت باسم لا خلاف في المراد به.
  static const _famousAyahs = {
    'الكرسي': (2, 255),
    'الدين': (2, 282),
    'المداينه': (2, 282),
    'المباهله': (3, 61),
    'الوضوء': (5, 6),
    'النور': (24, 35),
  };

  static const _tafsirNames = {
    'السعدي': 'saadi',
    'الطبري': 'tabary',
    'ابن كثير': 'katheer',
    'البغوي': 'baghawy',
    'القرطبي': 'qurtubi',
    'الميسر': 'moyassar',
    'المختصر': 'mukhtasar_ar',
    'الجلالين': 'jalalayn',
    'ابن عاشور': 'ibn_ashur',
    'ابن عطيه': 'ibn_atiyyah',
    'ابن جزي': 'ibn_juzay',
    'الوسيط': 'wasit',
    'الماثور': 'mathur',
    'مقاتل': 'muqatil',
    'النسفي': 'nasafi',
    'الرازي': 'razi',
    'الماوردي': 'mawardi',
    'السمرقندي': 'samarqandi',
    'الالوسي': 'alusi',
    'الايجي': 'iji',
  };

  static const _ten = {'عشر', 'عشره'};
  static final _units = _numbers([
    'الاولي اولي واحد واحده الحاديه الواحده',
    'الثانيه ثانيه اثنان اثنين اثنتان اثنتين',
    'الثالثه ثالثه ثلاثه ثلاث',
    'الرابعه رابعه اربعه اربع',
    'الخامسه خامسه خمسه خمس',
    'السادسه سادسه سته ست',
    'السابعه سابعه سبعه سبع',
    'الثامنه ثامنه ثمانيه ثماني ثمان',
    'التاسعه تاسعه تسعه تسع',
    'العاشره عاشره عشره',
  ], 1);
  static final _tens = _numbers(
    [
      'العشرون العشرين عشرون عشرين',
      'الثلاثون الثلاثين ثلاثون ثلاثين',
      'الاربعون الاربعين اربعون اربعين',
      'الخمسون الخمسين خمسون خمسين',
      'الستون الستين ستون ستين',
      'السبعون السبعين سبعون سبعين',
      'الثمانون الثمانين ثمانون ثمانين',
      'التسعون التسعين تسعون تسعين',
    ],
    10,
    first: 20,
  );
  static final _hundreds = _numbers([
    'المايه مايه الميه ميه',
    'المايتين مايتين المايتان مايتان الميتين ميتين الميتان ميتان',
  ], 100);

  static Map<String, int> _numbers(
    List<String> groups,
    int step, {
    int? first,
  }) => {
    for (final (index, group) in groups.indexed)
      for (final word in group.split(' ')) word: (first ?? step) + index * step,
  };
}
