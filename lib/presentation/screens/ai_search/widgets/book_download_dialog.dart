part of '../ai_search.dart';

/// يعرض تحميل الكتاب، ويفتحه على صفحته حين يكتمل ما دامت النافذة ظاهرة.
///
/// زر الإلغاء يوقف التحميل. أما الضغط خارجها فيغلقها ويستمر التحميل دون أن
/// يُفتح الكتاب فجأة، وفتحها ثانيةً أثناءه يتابعه.
///
/// ```dart
/// Get.dialog(BookDownloadDialog(place: place));
/// ```
class BookDownloadDialog extends StatefulWidget {
  const BookDownloadDialog({super.key, required this.place});

  final BookPlace place;

  @override
  State<BookDownloadDialog> createState() => _BookDownloadDialogState();
}

class _BookDownloadDialogState extends State<BookDownloadDialog> {
  final _booksCtrl = BooksController.instance;
  late final Worker _downloads;

  Book get _book => widget.place.match.book;

  @override
  void initState() {
    super.initState();
    _downloads = ever(_booksCtrl.state.downloaded, (_) => _openWhenReady());
  }

  @override
  void dispose() {
    _downloads.dispose();
    super.dispose();
  }

  void _openWhenReady() {
    if (!mounted || !_booksCtrl.isBookDownloaded(_book.bookNumber)) return;
    // أُغلقت، أو فُتحت فوقها شاشة أخرى.
    if (ModalRoute.of(context)?.isCurrent != true) return;
    // لا Get.back: إن كان إشعار ظاهرًا أغلقه وترك النافذة.
    Navigator.of(context).pop();
    _booksCtrl.moveToBookPageByNumber(widget.place.page - 1, _book.bookNumber);
  }

  Future<void> _download() async {
    await _booksCtrl.downloadBook(
      _book.bookNumber,
      _book.bookType,
      widget.place.match.collection.bookUrlType,
    );
    _openWhenReady();
  }

  void _cancel() {
    Navigator.of(context).pop();
    if (_booksCtrl.state.downloading[_book.bookNumber] == true) {
      _booksCtrl.cancelBookDownload(_book.bookNumber);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colorScheme;
    return Dialog(
      backgroundColor: colors.primaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TitleWidget(title: _book.bookFullName, horizontalPadding: 0.0),
            const Gap(12),
            Text(
              'please_download_book_first'.tr,
              style: AppTextStyles.titleMedium(
                fontSize: 14,
                color: colors.inversePrimary.withValues(alpha: 0.6),
              ),
            ),
            const Gap(16),
            Obx(() {
              final state = _booksCtrl.state;
              final isDownloading = state.downloading[_book.bookNumber] == true;
              final progress = state.downloadProgress[_book.bookNumber] ?? 0;
              return ContainerButton(
                onPressed: isDownloading ? null : _download,
                height: 44,
                width: Get.width,
                verticalPadding: 0.0,
                horizontalPadding: 0.0,
                isTitleCentered: true,
                progressBackgroundColor: colors.primary.withValues(alpha: 0.2),
                progressColor: colors.primary,
                svgPath: SvgPath.svgAudioDownload,
                backgroundColor: colors.surface,
                svgColor: colors.secondaryContainer,
                // الزر يقرأ النسبة عددًا صحيحًا.
                downloadProgress: progress.toStringAsFixed(0),
                isDownloading: isDownloading,
                title: isDownloading ? 'downloading'.tr : 'download'.tr,
              );
            }),
            const Gap(16),
            TextButton(
              onPressed: _cancel,
              child: Text('cancel'.tr, style: AppTextStyles.titleSmall()),
            ),
          ],
        ),
      ),
    );
  }
}
