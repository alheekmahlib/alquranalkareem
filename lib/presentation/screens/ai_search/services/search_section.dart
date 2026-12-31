part of '../ai_search.dart';

/// قسم من أقسام البحث على الجهاز.
class SearchSection {
  const SearchSection({
    required this.id,
    required this.titleKey,
    required this.descriptionKey,
    this.file,
  });

  final String id;
  final String titleKey;
  final String descriptionKey;

  /// ملف القسم في الإصدار الثالث، أو null إن لم يُبنَ بعد.
  final SearchFile? file;

  // تُترجم عند العرض لا عند الإنشاء، فتتبع تغيير اللغة.
  String get title => titleKey.tr;
  String get description => descriptionKey.tr;

  static List<SearchSection> all = [quranTafsir, hadith, aqeedah, fiqh, seerah];

  static final quranTafsir = SearchSection(
    id: 'quran_tafsir',
    titleKey: 'quranTafsir',
    descriptionKey: 'quranTafsirDescription',
    file: SearchFiles.sections['quran_tafsir'],
  );

  static final hadith = SearchSection(
    id: 'hadith',
    titleKey: 'hadith',
    descriptionKey: 'hadithsDescription',
    file: SearchFiles.sections['hadith'],
  );

  static final aqeedah = SearchSection(
    id: 'aqeedah',
    titleKey: 'aqeedah',
    descriptionKey: 'aqeedahDescription',
    file: SearchFiles.sections['aqeedah'],
  );

  static final fiqh = SearchSection(
    id: 'fiqh',
    titleKey: 'fiqh',
    descriptionKey: 'fiqhDescription',
    file: SearchFiles.sections['fiqh'],
  );

  static final seerah = SearchSection(
    id: 'seerah',
    titleKey: 'seerah',
    descriptionKey: 'seerahDescription',
    file: SearchFiles.sections['seerah'],
  );
}
