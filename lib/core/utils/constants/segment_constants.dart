/// ثوابت ملفات segments — خريطة القراء الذين لديهم ملفات توقيت
///
/// مصدران للتوقيت:
/// 1. ملفات GitHub (`segmentReaders`): ملف واحد مضغوط لكل قارئ.
/// 2. واجهة mp3quran v4 (`mp3quranReaders`): توقيت كلمات لكل سورة على حدة،
///    مقيس على ملفات خوادم mp3quran نفسها التي يشغّلها هؤلاء القراء.
class SegmentConstants {
  SegmentConstants._();

  static const String baseUrl =
      'https://github.com/alheekmahlib/Islamic_database/releases/download/audio_segments/';

  /// readerIndex (من ReadersConstants.activeSurahReaders) → اسم ملف segment
  static const Map<int, String> segmentReaders = {
    0: 'abdul_basit', // عبد الباسط
    1: 'al_minshawy', // محمد المنشاوي
    2: 'al_husary', // محمود الحصري
    4: 'al_muaiqly', // ماهر المعيقلي
    5: 'al_shuraym', // سعود الشريم
    6: 'al_ghamidi', // سعد الغامدي
    8: 'al_qatami', // ناصر القطامي
    13: 'ad_dussary', // ياسر الدوسري
    14: 'al_juhaynee', // عبد الله الجهني
    15: 'fares_abbad', // فارس عباد
  };

  /// رابط واجهة mp3quran v4
  static const String mp3quranBaseUrl = 'https://api.mp3quran.net/v4';

  /// readerIndex → رمز التلاوة (recitation code) في mp3quran.
  /// يجب أن يطابق رابطُ الصوت في `surahReaderInfo` ملفَ التلاوة نفسه.
  ///
  /// لإضافة قارئ جديد من mp3quran:
  /// 1. في `surahReaderInfo`: `readerNamePath: '<code>/'` و`url: ReadersConstants.surahUrl7`
  ///    (أي `https://cdn.mp3quran.net/audio/<code>/NNN.mp3`).
  /// 2. هنا: `<index>: '<code>'`، ويجب أن تكون للتلاوة `has_ayah_timings: true`
  ///    في `GET /v4/recitations/<code>`.
  static const Map<int, String> mp3quranReaders = {
    3: 'ahmad-ajmi/r1', // أحمد العجمي
    7: 'mustafa-azzawi/r1', // مصطفى العزاوي
    9: 'peshawa-kurdi/r1', // بيشه وا قادر الكردي
    10: 'shirzad-taher/r1', // شيرزاد طاهر
    11: 'abdulrahman-oosi/r1', // عبدالرحمن العوسي
    12: 'wadee-yamani/r1', // وديع اليمني
    16: 'muhammad-ayyub/r1', // محمد أيوب
    17: 'maher-muaiqly/r3', // ماهر المعيقلي - مجوّد
    18: 'ahmad-nufais/r1', // أحمد النفيس
    19: 'yasser-dosari/r1', // ياسر الدوسري (server11)
    20: 'ali-jaber/r1', // علي جابر
    21: 'badr-turki/r1', // بدر التركي
    22: 'neama-hassan/r1', // نعمة الحسان
    23: 'muftah-saltani/r3', // مفتاح السلطاني
    24: 'dawood-hamza/r1', // داود حمزة
    25: 'raad-kurdi/r1', // رعد الكردي
  };

  /// هل القارئ يدعم segments (من أي مصدر)
  static bool hasSegments(int readerIndex) =>
      segmentReaders.containsKey(readerIndex) ||
      mp3quranReaders.containsKey(readerIndex);

  /// هل توقيت القارئ من mp3quran (مولَّد آلياً، ويُحمَّل لكل سورة)
  static bool isMp3Quran(int readerIndex) =>
      mp3quranReaders.containsKey(readerIndex);

  /// رابط تحميل ملف segment لقارئ معين (مصدر GitHub فقط)
  static String? segmentUrl(int readerIndex) {
    final fileName = segmentReaders[readerIndex];
    if (fileName == null) return null;
    return '$baseUrl$fileName.json.gz';
  }

  /// اسم الملف المحلي لقارئ معين (مصدر GitHub فقط)
  static String? localFileName(int readerIndex) {
    final fileName = segmentReaders[readerIndex];
    if (fileName == null) return null;
    return '$fileName.json';
  }

  /// رابط توقيت كلمات سورة من mp3quran
  static String? mp3quranWordTimingsUrl(int readerIndex, int surahNumber) {
    final code = mp3quranReaders[readerIndex];
    if (code == null) return null;
    return '$mp3quranBaseUrl/recitations/$code/surahs/$surahNumber/word-timings';
  }

  /// المسار المحلي النسبي لتوقيت سورة من mp3quran
  static String? mp3quranLocalPath(int readerIndex, int surahNumber) {
    final code = mp3quranReaders[readerIndex];
    if (code == null) return null;
    final folder = code.replaceAll('/', '_');
    return 'mp3q/$folder/${surahNumber.toString().padLeft(3, '0')}.json';
  }

  /// مجلد الكاش المحلي
  static const String cacheDir = 'audio_segments';
}
