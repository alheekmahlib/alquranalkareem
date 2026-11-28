part of 'sync.dart';

/// متحكم شاشة مسح QR للانضمام لمجموعة مزامنة — يملك ماسح الكاميرا وخط
/// المسح المتحرك وحالة الالتقاط، ويعيد رمز الغرفة عبر Get.back.
class SyncScannerController extends GetxController
    with GetSingleTickerProviderStateMixin {
  final RxBool captured = false.obs;

  /// ماسح QR فقط: صيغة واحدة تُفكّك كل إطار أسرع من البحث في كل الصيغ،
  /// وtryHarder مفعّل ضمن إعدادات الكاميرا الافتراضية.
  late final ScannerController scanner;

  bool _handled = false;
  late final AnimationController scanLine;

  @override
  void onInit() {
    super.onInit();
    scanner = ScannerController(formats: const {BarcodeFormat.qrCode});
    scanLine = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void onClose() {
    scanner.dispose();
    scanLine.dispose();
    super.onClose();
  }

  void onDetect(BarcodeCapture capture) {
    if (_handled) return;
    // نص الرمز لا يكون null في flutter_zxing 4.
    final raw = capture.barcode.text;
    if (!SyncLogic.isLikelyRoomCode(raw)) return;
    _handled = true;
    final context = Get.context;
    if (context == null || MediaQuery.disableAnimationsOf(context)) {
      Get.back<String>(result: raw);
      return;
    }
    // نبضة التقاط قصيرة قبل العودة — إشارة بصرية أن الرمز قُرئ.
    captured.value = true;
    Future.delayed(const Duration(milliseconds: 320), () {
      if (!isClosed) Get.back<String>(result: raw);
    });
  }
}

/// يربط متحكم الشاشة بدورة حياة مسارها — يُنشأ عند الدخول ويُدمَّر عند الخروج.
class SyncScannerBinding extends Bindings {
  @override
  void dependencies() {
    Get.put(SyncScannerController());
  }
}
