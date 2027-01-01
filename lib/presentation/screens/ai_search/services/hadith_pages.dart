part of '../ai_search.dart';

/// موضع نص في كتاب من المكتبة. الصفحات تبدأ من 1.
typedef BookPlace = ({LocalSearchBookMatch match, int page});

/// صفحة كل حديث في كتابه من المكتبة.
///
/// الخادم وملف القسم يعرّفان الحديث برقمه لا بصفحته، فصفحاته محسوبة مسبقًا
/// في [_asset] (`tools/midad_index/hadith_pages.py`). والحديث الذي لم يتأكد
/// موضعه لا صفحة له.
class HadithPages {
  HadithPages._(this._books);

  factory HadithPages.fromJson(List<dynamic> json) => HadithPages._({
    for (final book in json.cast<Map<String, dynamic>>())
      book['source'] as String: _HadithBook(book),
  });

  static Future<HadithPages> load() async =>
      HadithPages.fromJson(jsonDecode(await rootBundle.loadString(_asset)));

  static const _asset = 'assets/json/midad_hadith_pages.json';

  /// أرقام الخادم تبدأ بعد هذا، وأرقام ملف القسم دونه بكثير.
  static const _serverIds = 10000000;

  static final _number = RegExp(r'حديث رقم (\d+)');

  final Map<String, _HadithBook> _books;

  /// عنوان الكتاب في المكتبة وصفحة الحديث فيه، أو null إن لم تُعرف.
  ///
  /// [id] معرّف الحديث في الخادم أو في ملف القسم. و[reference] مرجعه المعروض
  /// («كتاب الجمعة، حديث رقم 941»)، فإن خالف رقمُه رقمَ الجدول فقد تغيرت
  /// المعرّفات ولا يُوثق بالصفحة.
  ({String title, int page})? find(String source, int id, String reference) {
    final book = _books[source];
    if (book == null) return null;
    final at = id - (id >= _serverIds ? book.server : book.device);
    if (at < 0 || at >= book.pages.length) return null;
    final page = book.pages[at];
    final number = _number.firstMatch(reference)?[1];
    if (page == null || number == null) return null;
    if (int.parse(number) != book.numbers[at]) return null;
    return (title: book.title, page: page);
  }
}

class _HadithBook {
  _HadithBook(Map<String, dynamic> json)
    : title = json['library'] as String,
      server = json['server'] as int,
      device = json['device'] as int,
      numbers = _sums(json['numbers'] as List),
      pages = _sums(json['pages'] as List);

  final String title;

  /// معرّف أول حديث في الخادم وفي ملف القسم، وما بعده متتابع.
  final int server;
  final int device;

  final List<int?> numbers;
  final List<int?> pages;

  /// كل قيمة محفوظة فرقًا عن التي قبلها.
  static List<int?> _sums(List<dynamic> steps) {
    var last = 0;
    return [
      for (final step in steps) step == null ? null : last += step as int,
    ];
  }
}
