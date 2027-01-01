import 'dart:convert';
import 'dart:io';

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:alquranalkareem/presentation/screens/books/books.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/midad/support.dart';

/// الجدول المشحون مع التطبيق نفسه، لا نسخة للاختبار.
void main() {
  late HadithPages pages;
  late List<BookCollection> library;

  setUpAll(() {
    List<dynamic> read(String path) =>
        jsonDecode(File(path).readAsStringSync()) as List;
    pages = HadithPages.fromJson(read('assets/json/midad_hadith_pages.json'));
    library = [
      for (final item in read('assets/json/collections_v2.json'))
        BookCollection.fromJson(item as Map<String, dynamic>),
    ];
  });

  // الحديث 941 من كل كتاب: معرّفه في الخادم وفي ملف القسم، وصفحته، ورقم الكتاب.
  const known = {
    'صحيح البخاري': (10100901, 901, 1532, 1681),
    'صحيح مسلم': (10201648, 8756, 2112, 1727),
    'سنن أبي داود': (10300809, 13365, 823, 117359),
    'جامع الترمذي': (10400864, 18019, 1117, 1363),
    'سنن النسائي': (10500931, 22017, 791, 1339),
    'سنن ابن ماجه': (10600931, 27712, 665, 98138),
  };

  for (final MapEntry(key: source, value: (server, device, page, number))
      in known.entries) {
    test('$source opens the edition its pages were counted in', () {
      const reference = 'كتاب الصلاة، حديث رقم 941، 942';
      final online = pages.find(source, server, reference)!;
      expect(online.page, page);
      expect(pages.find(source, device, reference), online);
      final match = LocalSearchBookResolver.resolve(online.title, library)!;
      expect(match.book.bookNumber, number);
      expect(match.book.bookType, 'hadiths');
      expect(page, lessThanOrEqualTo(match.book.pageTotal));
    });
  }

  test('a hadith that cannot be placed for certain has no page', () {
    const source = 'صحيح البخاري';
    const reference = 'كتاب الجمعة، حديث رقم 941';
    // تغيرت المعرّفات: الرقم المعروض غير رقم الجدول.
    expect(pages.find(source, 10100902, reference), isNull);
    expect(pages.find(source, 901, 'كتاب الجمعة'), isNull);
    // لم يوجد موضعه في الكتاب.
    expect(pages.find(source, 10100617, 'حديث رقم 646'), isNull);
    // خارج الكتاب أو من كتاب غيره.
    expect(pages.find(source, 7109, reference), isNull);
    expect(pages.find('موطأ مالك', 901, reference), isNull);
    expect(pages.find('صحيح مسلم', 10100901, reference), isNull);
  });

  test('hadiths of a real server answer are found', () {
    final hadiths = midadExtract(
      'search_hadith',
      source: QuotationSource.heekmah,
      limit: 10,
    );
    expect(hadiths, isNotEmpty);
    for (final hadith in hadiths) {
      final saved = Quotation.fromJson(
        jsonDecode(jsonEncode(hadith.toJson())) as Map<String, dynamic>,
      );
      expect(saved.hadithId, greaterThan(10000000));
      expect(
        pages.find(saved.bookSourceName!, saved.hadithId!, saved.attribution!),
        isNotNull,
        reason: saved.attribution,
      );
    }
  });
}
