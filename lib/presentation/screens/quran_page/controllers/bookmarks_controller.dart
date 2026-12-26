part of '../quran.dart';

class BookmarksController extends GetxController {
  static BookmarksController get instance =>
      GetInstance().putOrFind(() => BookmarksController());
  final RxList<Bookmark> bookmarksList = <Bookmark>[].obs;
  final List<BookmarksAyah> bookmarkTextList = RxList<BookmarksAyah>();
  late int lastBook;
  final quranCtrl = QuranController.instance;
  final generalCtrl = GeneralController.instance;

  @override
  Future<void> onInit() async {
    super.onInit();
    await getBookmarks();
    await getBookmarksText();
  }

  Future<void> addBookmarks(
    int pageNum,
    String surahName,
    String lastRead,
  ) async {
    try {
      int? bookmark = await DbBookmarkHelper.addBookmark(
        BookmarksCompanion(
          sorahName: drift.Value(surahName),
          pageNum: drift.Value(pageNum),
          lastRead: drift.Value(lastRead),
        ),
      );
      getBookmarks();
      print('bookmark number: $bookmark');
    } catch (e, stacktrace) {
      // طباعة تفاصيل الخطأ مع الاستثناء والمكدس الكامل
      print('Error adding bookmark: $e');
      print('Stacktrace: $stacktrace');
    }
  }

  Future<void> getBookmarks() async {
    final bookmarks = await DbBookmarkHelper.queryB();
    bookmarksList.assignAll(bookmarks);
    update(['bookmarked']);
    quranCtrl.update(['pageBookmarked']);
    quranCtrl.update(['clearSelection']);
  }

  Future<bool> deleteBookmarks(int pageNum) async {
    Bookmark? bookmarkToDelete = bookmarksList.firstWhereOrNull(
      (bookmark) => bookmark.pageNum == pageNum,
    );

    if (bookmarkToDelete != null) {
      await DbBookmarkHelper.deleteBookmark(bookmarkToDelete);
      // تأكد من إزالة العلامة المرجعية من القائمة المحلية
      bookmarksList.remove(bookmarkToDelete);
      Get.context!.showCustomErrorSnackBar('deletedBookmark'.tr, isDone: false);
      sl<QuranController>().update(['pageBookmarked']);
      return true;
    }
    return false;
  }

  void updateBookmarks(Bookmark? bookmark) async {
    await DbBookmarkHelper.updateBookmarks(bookmark!);
    getBookmarks();
  }

  RxBool hasPageBookmark(int pageNum) {
    return (bookmarksList.firstWhereOrNull(((b) => b.pageNum == pageNum)) !=
            null)
        ? true.obs
        : false.obs;
  }

  void addPageBookmarkOnTap(int index) {
    if (hasPageBookmark(index + 1).value) {
      deleteBookmarks(index + 1);
    } else {
      addBookmarks(
        index + 1,
        quranCtrl.getCurrentSurahByPage(index).arabicName,
        generalCtrl.state.timeNow.dateNow,
      ).then(
        (_) => Get.context!.showCustomErrorSnackBar(
          'addBookmark'.tr,
          isDone: true,
        ),
      );
      log('page number: $index', name: 'BookmarksController');
    }
  }

  /// =================================================================

  Future<void> getBookmarksText() async {
    final List<BookmarksAyah> bookmarksText = await DbBookmarkHelper.queryT();
    bookmarkTextList.assignAll(bookmarksText); // تحديث القائمة
    update(['ayah_bookmarked']);
    quranCtrl.update(['bookmarked']);
    quranCtrl.update(['clearSelection']);
  }

  /// يحذف إشارة آية برقمها المحفوظ (بعدّ حفص).
  Future<bool> deleteBookmarksText(int hafsUq) =>
      _deleteBookmarksTextWhere((bookmark) => bookmark.ayahUQNumber == hafsUq);

  /// يحذف كل إشارات [ayah]: قد تجمع آية من غير حفص آيتين منه.
  Future<bool> deleteAyahBookmarks(AyahModel ayah) => _deleteBookmarksTextWhere(
    (bookmark) => ayah.matchesHafsUq(bookmark.ayahUQNumber),
  );

  Future<bool> _deleteBookmarksTextWhere(
    bool Function(BookmarksAyah bookmark) test,
  ) async {
    var deleted = false;
    for (final bookmark in bookmarkTextList.where(test).toList()) {
      final result = await DbBookmarkHelper.deleteBookmarkText(bookmark);
      if (result <= 0) continue;
      // تأكد من إزالة العلامة المرجعية من القائمة المحلية
      bookmarkTextList.remove(bookmark);
      deleted = true;
    }
    if (deleted) {
      Get.context!.showCustomErrorSnackBar('deletedBookmark'.tr, isDone: false);
      getBookmarksText();
    }
    return deleted;
  }

  void updateBookmarksText(BookmarksAyah? bookmarksText) async {
    await DbBookmarkHelper.updateBookmarksText(bookmarksText!);
    await getBookmarksText();
  }

  /// هل لـ[ayah] إشارة محفوظة؟ الإشارات محفوظة بعدّ حفص، فتبقى على آيتها
  /// مهما كانت الرواية المعروضة.
  bool hasBookmark(AyahModel ayah) =>
      bookmarkTextList.any((b) => ayah.matchesHafsUq(b.ayahUQNumber));

  Future<void> addBookmarkText(
    String surahName,
    int surahNum,
    int pageNum,
    AyahModel ayah,
    String lastRead,
  ) async {
    try {
      int? bookmark = await DbBookmarkHelper.addBookmarkText(
        BookmarksAyahsCompanion(
          surahName: drift.Value(surahName),
          surahNumber: drift.Value(surahNum),
          pageNumber: drift.Value(pageNum),
          ayahNumber: drift.Value(HafsNumbering.of(ayah.hafsFirstUQ).ayah),
          ayahUQNumber: drift.Value(ayah.hafsFirstUQ),
          lastRead: drift.Value(lastRead),
        ),
      );
      getBookmarksText();
      print('bookmark number: $bookmark');
    } catch (e, stacktrace) {
      // طباعة تفاصيل الخطأ مع الاستثناء والمكدس الكامل
      print('Error adding bookmark: $e');
      print('Stacktrace: $stacktrace');
    }
  }
}
