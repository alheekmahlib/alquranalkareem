part of '../ai_search.dart';

/// ملف من ملفات بحث مداد، يُنزَّل مضغوطًا ويُفك على الجهاز.
class SearchFile {
  const SearchFile({
    required this.name,
    required this.tag,
    required this.bytes,
    required this.downloadBytes,
    required this.sha256,
  });

  final String name;

  /// وسم الإصدار الذي رُفع فيه.
  final String tag;

  /// الحجم على الجهاز، و[sha256] بصمته بعد فك الضغط.
  final int bytes;
  final int downloadBytes;
  final String sha256;
}

/// `1.8 MB` أو `16 MB`.
String formatMegabytes(int bytes) {
  final megabytes = bytes / 1e6;
  final digits = bytes > 0 && megabytes < 10 ? 1 : 0;
  return '${megabytes.toStringAsFixed(digits)} MB';
}

/// `5.2 / 16 MB`.
String formatProgress(double progress, int bytes) =>
    '${(progress * bytes / 1e6).toStringAsFixed(1)} / ${formatMegabytes(bytes)}';

typedef SearchFileFetch =
    Future<File> Function(
      SearchFile file, {
      void Function(double progress)? onProgress,
      CancelToken? cancelToken,
    });

/// ملفات البحث على الجهاز. لا يظهر الملف باسمه إلا بعد التحقق من بصمته،
/// فوجوده يعني أنه كامل وصحيح.
///
/// مجلدها غير مجلد الإصدار السابق، فلا يمس التنزيل ما يعمل عند المستخدم.
class SearchFileStore {
  SearchFileStore({String? directory, SearchFileFetch? fetch})
    : _directory = directory,
      _fetch = fetch ?? _download;

  /// يُغيَّر في التجربة المحلية وحدها: `--dart-define=MIDAD_FILES=…`.
  static const _releases = String.fromEnvironment(
    'MIDAD_FILES',
    defaultValue:
        'https://github.com/alheekmahlib/Islamic_database/releases/download',
  );

  String? _directory;
  final SearchFileFetch _fetch;

  Future<String> get directory async => _directory ??=
      '${(await getApplicationSupportDirectory()).path}/ai_search_v3';

  Future<String> pathOf(SearchFile file) async =>
      '${await directory}/${file.name}';

  Future<bool> isInstalled(SearchFile file) async =>
      File(await pathOf(file)).exists();

  /// ينزّل [file] ويفك ضغطه ويتحقق منه ثم يضعه باسمه. لا يفعل شيئًا إن وُجد.
  ///
  /// يرمي [DioException] عند الإلغاء أو انقطاع الشبكة، و[FormatException] إن
  /// كان الملف تالفًا، و[FileSystemException] إن تعذّرت الكتابة (امتلاء الجهاز
  /// مثلًا)، وعندها يبقى التنزيل ليُستعمل في المحاولة التالية.
  Future<void> install(
    SearchFile file, {
    void Function(double progress)? onProgress,
    void Function()? onCheck,
    CancelToken? cancelToken,
  }) async {
    if (await isInstalled(file)) return;
    final path = await pathOf(file);
    final part = '$path.part';
    await Directory(await directory).create(recursive: true);
    final packed = await _fetch(
      file,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    onCheck?.call();
    try {
      _throwIfCancelled(cancelToken);
      final from = packed.path;
      await Isolate.run(() => _unpack(from, part, file));
      _throwIfCancelled(cancelToken);
      await File(part).rename(path);
    } on FormatException {
      await _deleteIfExists(packed);
      rethrow;
    } finally {
      await _deleteIfExists(File(part));
    }
    await _deleteIfExists(packed);
  }

  Future<void> delete(SearchFile file) async =>
      _deleteIfExists(File(await pathOf(file)));

  static Future<void> _unpack(String from, String to, SearchFile file) async {
    late Digest digest;
    final hash = sha256.startChunkedConversion(
      ChunkedConversionSink.withCallback((all) => digest = all.single),
    );
    var length = 0;
    final out = await File(to).open(mode: FileMode.write);
    try {
      await for (final chunk in File(from).openRead().transform(gzip.decoder)) {
        length += chunk.length;
        hash.add(chunk);
        await out.writeFrom(chunk);
      }
    } finally {
      await out.close();
    }
    hash.close();
    if (length != file.bytes || digest.toString() != file.sha256) {
      throw FormatException('Not the released ${file.name}: $length bytes');
    }
  }

  static void _throwIfCancelled(CancelToken? token) {
    if (token?.isCancelled ?? false) {
      throw DioException(
        requestOptions: RequestOptions(),
        type: DioExceptionType.cancel,
      );
    }
  }

  static Future<void> _deleteIfExists(File file) async {
    if (await file.exists()) await file.delete();
  }

  /// يستمر التنزيل إن خرج المستخدم من التطبيق، ويكمل من حيث توقف.
  static Future<File> _download(
    SearchFile file, {
    void Function(double progress)? onProgress,
    CancelToken? cancelToken,
  }) {
    // البصمة في الاسم: لا يُستعمل تنزيل بقي من ملف سابق.
    final name = '${file.tag}_${file.sha256.substring(0, 8)}_${file.name}.gz';
    return AppDownloads.downloadFile(
      DownloadRequest(
        id: 'ai_search_$name',
        url: '$_releases/${file.tag}/${file.name}.gz',
        fileName: name,
        directory: 'ai_search_downloads',
        group: DownloadGroups.aiSearch,
        displayName:
            SearchSection.all.firstWhereOrNull((s) => s.file == file)?.title ??
            'sharedFiles'.tr,
      ),
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
  }
}
