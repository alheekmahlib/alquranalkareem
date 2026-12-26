import 'dart:io';

import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:quran_library/quran_library.dart';

/// مسار ملف الآية في رابط القارئ وفي مجلد `quran_library` على الجهاز.
String ayahAudioFileName(
  ReaderInfo reader, {
  required int surahNumber,
  required int ayahNumber,
  required int ayahUQNumber,
}) {
  final file = reader.url == ReadersConstants.ayahs1stSource
      ? '$ayahUQNumber'
      : '${'$surahNumber'.padLeft(3, '0')}${'$ayahNumber'.padLeft(3, '0')}';
  return '${reader.readerNamePath}/$file.mp3';
}

/// ينزّل ملف آية إلى [path]. يظهر الملف بعد اكتماله فقط.
///
/// قد يكون [url] مقطعًا من ملف سورة، على الصورة `…/002.mp3#bytes=10-20/30`
/// (أول بايت، والبايت الذي بعد آخره، وحجم الملف كله)، كما في قرّاء الروايات
/// الذين لهم ملفات سور فقط: يُطلب المقطع وحده.
///
/// يرمي [DioException] عند فشل الاتصال أو الإلغاء، و[FormatException] إن تغيّر
/// الملف على الخادم: مواضع الآيات فيه لا تصلح لغيره.
Future<void> downloadAyahAudio(
  Dio dio,
  String url,
  String path, {
  CancelToken? cancelToken,
  ProgressCallback? onReceiveProgress,
}) async {
  final partFile = File('$path.part');
  await partFile.parent.create(recursive: true);
  final piece = RegExp(r'^(.+)#bytes=(\d+)-(\d+)/(\d+)$').firstMatch(url);
  if (piece == null) {
    await dio.download(
      url,
      partFile.path,
      cancelToken: cancelToken,
      onReceiveProgress: onReceiveProgress,
    );
  } else {
    final start = int.parse(piece[2]!);
    final end = int.parse(piece[3]!);
    final response = await dio.get<List<int>>(
      piece[1]!,
      cancelToken: cancelToken,
      onReceiveProgress: onReceiveProgress,
      options: Options(
        responseType: ResponseType.bytes,
        headers: {'Range': 'bytes=$start-${end - 1}'},
        validateStatus: (status) => status == 206,
      ),
    );
    final bytes = response.data!;
    final range = response.headers.value('content-range');
    if (bytes.length != end - start ||
        (range != null && !range.endsWith('/${piece[4]}'))) {
      throw FormatException('unexpected audio file: $url ($range)');
    }
    await partFile.writeAsBytes(bytes);
  }
  await partFile.rename(path);
}

/// خدمة تحميل صوت الآية لأغراض المشاركة.
///
/// تستخدم نفس بنية المجلدات التي تستخدمها مكتبة quran_library
/// لتجنب التحميل المزدوج والاستفادة من الكاش الموجود.
class AyahAudioShareService extends GetxController {
  static AyahAudioShareService get instance =>
      GetInstance().putOrFind(() => AyahAudioShareService());

  final RxBool isDownloading = false.obs;
  final RxString downloadProgress = '0'.obs;

  final Dio _dio = Dio();
  CancelToken? _cancelToken;

  /// يُرجع ملف صوت الآية محلياً (من الكاش أو بعد التحميل).
  ///
  /// يُرجع `null` في حال فشل التحميل أو الإلغاء.
  Future<File?> getAyahAudioFile({
    required int surahNumber,
    required int ayahNumber,
    required int ayahUQNumber,
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final reader = _currentReader;
    final fileName = ayahAudioFileName(
      reader,
      surahNumber: surahNumber,
      ayahNumber: ayahNumber,
      ayahUQNumber: ayahUQNumber,
    );
    final localPath = p.join(dir.path, fileName);

    final file = File(localPath);
    if (await file.exists()) return file;

    return _downloadAyahAudio(reader.ayahUrl(fileName), localPath);
  }

  /// يحمّل ملفات صوت لعدة آيات ويدمجها في ملف MP3 واحد.
  ///
  /// يستخدم الكاش الموجود لكل آية، ثم يلحق البايتات معاً.
  Future<File?> getAyahsAudioFileMerged({
    required int surahNumber,
    required List<AyahModel> ayahs,
  }) async {
    if (ayahs.isEmpty) return null;

    // آية واحدة: أعد استخدام الدالة الموجودة
    if (ayahs.length == 1) {
      return getAyahAudioFile(
        surahNumber: surahNumber,
        ayahNumber: ayahs.first.ayahNumber,
        ayahUQNumber: ayahs.first.ayahUQNumber,
      );
    }

    isDownloading.value = true;
    downloadProgress.value = '0';

    try {
      final mergedBytes = <int>[];

      for (int i = 0; i < ayahs.length; i++) {
        final a = ayahs[i];
        final file = await getAyahAudioFile(
          surahNumber: surahNumber,
          ayahNumber: a.ayahNumber,
          ayahUQNumber: a.ayahUQNumber,
        );
        if (file == null) return null;

        final bytes = await file.readAsBytes();
        // إزالة وسوم ID3v2 من الملفات اللاحقة لدمج نظيف
        if (i > 0) {
          mergedBytes.addAll(_stripId3v2(bytes));
        } else {
          mergedBytes.addAll(bytes);
        }

        downloadProgress.value = (((i + 1) / ayahs.length) * 100)
            .toInt()
            .toString();
      }

      // كتابة الملف المدمج في مجلد مؤقت
      final dir = await getTemporaryDirectory();
      final firstNum = ayahs.first.ayahNumber;
      final lastNum = ayahs.last.ayahNumber;
      final mergedPath = p.join(
        dir.path,
        '${surahNumber}_$firstNum-$lastNum.mp3',
      );
      final mergedFile = File(mergedPath);
      await mergedFile.writeAsBytes(mergedBytes);

      isDownloading.value = false;
      downloadProgress.value = '0';
      return mergedFile;
    } catch (e) {
      isDownloading.value = false;
      downloadProgress.value = '0';
      return null;
    }
  }

  /// يزيل وسم ID3v2 من بداية الملف إن وُجد (للملفات اللاحقة في الدمج).
  List<int> _stripId3v2(List<int> bytes) {
    if (bytes.length < 10) return bytes;
    // التحقق من بداية وسم ID3
    if (bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) {
      // حجم الوسم (synchsafe integer)
      final size =
          (bytes[6] << 21) | (bytes[7] << 14) | (bytes[8] << 7) | bytes[9];
      final headerSize = 10 + size;
      if (headerSize < bytes.length) {
        return bytes.sublist(headerSize);
      }
    }
    return bytes;
  }

  /// يلغي التحميل الجاري إن وُجد.
  void cancelDownload() {
    _cancelToken?.cancel();
    _cancelToken = null;
    isDownloading.value = false;
    downloadProgress.value = '0';
  }

  /// اسم القارئ الحالي المحدد.
  String get currentReaderName => _currentReader.name;

  // ─── Private ────────────────────────────────────────────

  ReaderInfo get _currentReader {
    final index = AudioCtrl.instance.state.ayahReaderIndex.value;
    return ReadersConstants.activeAyahReaders[index];
  }

  Future<File?> _downloadAyahAudio(String url, String localPath) async {
    _cancelToken = CancelToken();
    isDownloading.value = true;
    downloadProgress.value = '0';

    try {
      await downloadAyahAudio(
        _dio,
        url,
        localPath,
        cancelToken: _cancelToken,
        onReceiveProgress: (received, total) {
          if (total > 0) {
            downloadProgress.value = ((received / total) * 100)
                .toInt()
                .toString();
          }
        },
      );

      isDownloading.value = false;
      downloadProgress.value = '0';
      return File(localPath);
    } on FormatException {
      isDownloading.value = false;
      downloadProgress.value = '0';
      return null;
    } on DioException catch (e) {
      isDownloading.value = false;
      downloadProgress.value = '0';
      if (e.type == DioExceptionType.cancel) return null;
      rethrow;
    }
  }

  @override
  void onClose() {
    cancelDownload();
    _dio.close();
    super.onClose();
  }
}
