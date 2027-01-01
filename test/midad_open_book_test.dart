import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:alquranalkareem/presentation/screens/books/books.dart';
import 'package:connectivity_kit/connectivity_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:network_kit/network_kit.dart';
import 'package:path_provider/path_provider.dart';

import 'fixtures/midad/device.dart';

/// تنزيل من الذاكرة: لا يتقدم ولا ينتهي إلا حين يأمره الاختبار.
class _Downloads extends DownloadService {
  final _states = StreamController<DownloadState>.broadcast();
  final requested = <String>[];
  final canceled = <String>[];
  Completer<DownloadState>? _running;
  late String _id;

  @override
  Stream<DownloadState> get updates => _states.stream;

  @override
  List<DownloadState> statesInGroup(String group) => const [];

  @override
  void setNotifications(Map<String, DownloadNotifications> notifications) {}

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<DownloadState> download(
    DownloadRequest request, {
    bool redownload = false,
    void Function(DownloadState state)? onUpdate,
  }) {
    requested.add(request.id);
    _id = request.id;
    return (_running = Completer()).future;
  }

  @override
  Future<bool> cancel(String id) async {
    canceled.add(id);
    finish(DownloadStatus.canceled);
    return true;
  }

  void emit(DownloadStatus status, double progress) => _states.add(
    DownloadState(id: _id, group: 'books', status: status, progress: progress),
  );

  void finish(DownloadStatus status) {
    emit(status, status == DownloadStatus.completed ? 1 : 0);
    _running!.complete(DownloadState(id: _id, group: 'books', status: status));
  }
}

class _Connection extends ConnectionService {
  ConnectivityStatus status = ConnectivityStatus.wifi;

  @override
  ConnectivityStatus get currentStatus => status;

  @override
  Stream<ConnectivityStatus> get connectionStream => Stream.value(status);
}

void main() {
  const source = 'كتاب العقيدة الواسطية - ت ابن مانع';
  const number = 18098;
  late _Downloads downloads;
  late _Connection connection;
  late File file;

  setUpAll(initMidadStorage);

  /// الانتظار الحقيقي للملفات والأصول، ثم إطار للواجهة.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  void writeBook() => file.writeAsStringSync(
    jsonEncode({
      'info': {
        'title': source,
        'toc': [
          {'text': 'باب', 'page': 1},
        ],
      },
      'pages': [
        for (var i = 1; i <= 32; i++)
          {'text': '<p>صفحة $i</p>', 'page_number': i, 'page': i},
      ],
    }),
  );

  Future<BooksController> pump(WidgetTester tester) async {
    final device = FakeDevice();
    downloads = _Downloads();
    connection = _Connection();
    Get.put<DownloadService>(downloads);
    Get.put(ConnectionController(service: connection));
    Get.put(AiSearchController(device: device.search));
    late BooksController books;
    await tester.runAsync(() async {
      file = File(
        '${(await getApplicationDocumentsDirectory()).path}/$number.json',
      );
      if (file.existsSync()) file.deleteSync();
      books = Get.put(BooksController());
      while (books.state.isLoading.value) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    books.state.downloaded.clear();
    addTearDown(() {
      Get.reset();
      device.dispose();
    });
    await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
    await tester.pump(const Duration(seconds: 1));
    return books;
  }

  Future<void> open(WidgetTester tester, [int page = 12]) async {
    final ctrl = AiSearchController.instance;
    unawaited(ctrl.openBookPlace(ctrl.bookPlace(source, page: page)!));
    await settle(tester);
  }

  testWidgets('the dialog shows the progress of the download', (tester) async {
    await pump(tester);
    await open(tester);
    expect(find.text(source), findsOneWidget);
    await tester.tap(find.text('download'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    downloads.emit(DownloadStatus.running, 0.374);
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('37%'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  Future<void> expectOpened(WidgetTester tester, int page) async {
    expect(find.byType(Dialog, skipOffstage: false), findsNothing);
    final readers = find.byType(ReadViewScreen, skipOffstage: false);
    expect(readers, findsOneWidget);
    // الصفحة 12 ترتيبها 11 في القارئ.
    expect(
      (readers.evaluate().single.widget as ReadViewScreen).initialPage,
      page - 1,
    );
    // مهلة القارئ قبل قراءة الصفحات.
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> complete(WidgetTester tester) async {
    writeBook();
    downloads.finish(DownloadStatus.completed);
    await settle(tester);
    await settle(tester);
  }

  testWidgets('the book opens once at its page when it arrives', (
    tester,
  ) async {
    await pump(tester);
    await open(tester);
    await tester.tap(find.text('download'));
    await settle(tester);
    await complete(tester);
    tester.takeException();
    await expectOpened(tester, 12);
  });

  testWidgets('a downloaded book opens at its page without a dialog', (
    tester,
  ) async {
    final books = await pump(tester);
    writeBook();
    books.state.downloaded[number] = true;
    await open(tester, 32);
    await expectOpened(tester, 32);
  });

  testWidgets('two quick taps open one reader', (tester) async {
    final books = await pump(tester);
    writeBook();
    books.state.downloaded[number] = true;
    final ctrl = AiSearchController.instance;
    unawaited(ctrl.openBookPlace(ctrl.bookPlace(source, page: 12)!));
    await open(tester);
    await expectOpened(tester, 12);
  });

  testWidgets('a dialog closed during the download does not open the book', (
    tester,
  ) async {
    await pump(tester);
    await open(tester);
    await tester.tap(find.text('download'));
    await settle(tester);
    tester.takeException();
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);
    expect(find.byType(Dialog), findsNothing);
    await complete(tester);
    expect(find.byType(ReadViewScreen, skipOffstage: false), findsNothing);
  });

  testWidgets('cancel stops the download and closes the dialog', (
    tester,
  ) async {
    final books = await pump(tester);
    await open(tester);
    await tester.tap(find.text('download'));
    await settle(tester);
    await tester.tap(find.text('cancel'));
    await settle(tester);
    expect(downloads.canceled, ['book_$number']);
    expect(find.byType(Dialog), findsNothing);
    expect(books.state.downloading[number], isFalse);
    expect(find.byType(ReadViewScreen, skipOffstage: false), findsNothing);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('cancel before the download only closes the dialog', (
    tester,
  ) async {
    await pump(tester);
    await open(tester);
    await tester.tap(find.text('cancel'));
    await settle(tester);
    expect(downloads.canceled, isEmpty);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('a dialog opened again during the download opens the book', (
    tester,
  ) async {
    await pump(tester);
    await open(tester);
    await tester.tap(find.text('download'));
    await settle(tester);
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);
    await open(tester);
    await complete(tester);
    tester.takeException();
    expect(downloads.requested, hasLength(1));
    await expectOpened(tester, 12);
  });

  testWidgets('an open snackbar does not keep the dialog open', (tester) async {
    await pump(tester);
    await open(tester);
    await tester.tap(find.text('download'));
    await settle(tester);
    Get.snackbar('عنوان', 'رسالة');
    await settle(tester);
    await complete(tester);
    tester.takeException();
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    await expectOpened(tester, 12);
  });

  testWidgets('a failed download can be tried again', (tester) async {
    await pump(tester);
    await open(tester);
    await tester.tap(find.text('download'));
    await settle(tester);
    downloads.finish(DownloadStatus.failed);
    await settle(tester);
    tester.takeException();
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    expect(find.byType(Dialog), findsOneWidget);
    await tester.tap(find.text('download'));
    await settle(tester);
    expect(downloads.requested, hasLength(2));
  });

  testWidgets('nothing is requested without a connection', (tester) async {
    await pump(tester);
    ConnectionController.instance.connectionStatus.value =
        ConnectivityStatus.offline;
    await open(tester);
    await tester.tap(find.text('download'));
    await settle(tester);
    expect(downloads.requested, isEmpty);
    expect(find.text('noInternet'), findsOneWidget);
    expect(find.byType(Dialog), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
  });

  group('the button shows only for a page the library has', () {
    Future<void> show(
      WidgetTester tester,
      String book,
      String at, {
      String section = 'fiqh',
      int id = 1,
    }) async {
      final books = await pump(tester);
      final found = SearchResult(
        score: 1,
        sectionId: section,
        metadata: SearchMetadata.ofPassage(
          sectionId: section,
          id: id,
          text: 'نص',
          book: book,
          author: '',
          reference: at,
        ),
      );
      final ctrl = AiSearchController.instance;
      ctrl.state.completedCards.add('card_0');
      final library = books.state.booksInfo.toList();
      books.state.booksInfo.clear();
      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                SearchResultCard(result: found, cardKey: 'card_0'),
                QuotationCard(quotation: QuotationExtractor.fromDevice(found)),
              ],
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('navigateToBook'), findsNothing);
      books.state.booksInfo.value = library;
      ctrl.hadithPages.value = HadithPages.fromJson(
        jsonDecode(
              File('assets/json/midad_hadith_pages.json').readAsStringSync(),
            )
            as List,
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    testWidgets('a library book', (tester) async {
      await show(tester, source, '32');
      expect(find.text('navigateToBook'), findsNWidgets(2));
    });

    testWidgets('a page after its last', (tester) async {
      await show(tester, source, '33');
      expect(find.text('navigateToBook'), findsNothing);
    });

    testWidgets('a book that is not in the library', (tester) async {
      await show(tester, 'كتاب فقه السنة', '32');
      expect(find.text('navigateToBook'), findsNothing);
    });

    const hadith = 'كتاب الجمعة، حديث رقم 941';

    testWidgets('a hadith, whose book is offered at its page', (tester) async {
      await show(tester, 'صحيح البخاري', hadith, section: 'hadith', id: 901);
      final buttons = find.text('navigateToBook');
      expect(buttons, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        await tester.tap(buttons.at(i));
        await settle(tester);
        final dialog = tester.widget<BookDownloadDialog>(
          find.byType(BookDownloadDialog),
        );
        expect(dialog.place.match.book.bookNumber, 1681);
        expect(dialog.place.page, 1532);
        await tester.tap(find.text('cancel'));
        await settle(tester);
      }
    });

    testWidgets('a hadith whose page is not known', (tester) async {
      await show(tester, 'صحيح البخاري', hadith, section: 'hadith', id: 902);
      expect(find.text('navigateToBook'), findsNothing);
    });
  });
}
