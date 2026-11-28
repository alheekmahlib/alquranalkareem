import 'dart:io';

import 'package:alquranalkareem/presentation/screens/sync/sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_zxing/scanner.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.path);
  final String path;
  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

/// قناة حزمة camera — الحدّ الخارجي الذي يصل منه رفض الإذن.
const _cameraChannel = MethodChannel('plugins.flutter.io/camera');

/// يجعل المنصة ترفض إذن الكاميرا بالخطأ الذي ترسله فعلًا على iOS وAndroid.
void _denyCamera(WidgetTester tester) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    _cameraChannel,
    (MethodCall call) async => throw PlatformException(
      code: 'CameraAccessDenied',
      message: 'User did not grant camera permission',
    ),
  );
  addTearDown(() {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _cameraChannel,
      null,
    );
  });
}

/// يفتح شاشة المسح من صفحة سابقة ويسلّم ما أعادته إلى [onResult].
///
/// قناة الكاميرا مُمثَّلة في كل اختبار يفتح الشاشة، لا في اختبار رفض الإذن
/// وحده: بلا ردّ لا يكتمل فتح الكاميرا أبدًا في بيئة الاختبار، فيبقى طابور
/// الكاميرا الثابت في flutter_zxing معلّقًا على فتحٍ لا ينتهي، ويحجب فتحًا
/// لاحقًا في الاختبار التالي.
Future<void> _openScanner(
  WidgetTester tester,
  ValueChanged<String?> onResult,
) async {
  _denyCamera(tester);
  Get.testMode = true;
  await tester.pumpWidget(
    GetMaterialApp(
      home: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () async {
              onResult(
                await Get.to<String?>(
                  () => const SyncScannerScreen(),
                  binding: SyncScannerBinding(),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  // خط المسح يدور بلا توقف فلا يهدأ أي إطار: انتقال المسار يُقدَّم يدويًا.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// نتيجة مسح كما تصل من الكاميرا: رمز QR واحد يحمل [text].
BarcodeCapture _qrCapture(String text) => BarcodeCapture(
  barcodes: [
    Barcode(
      format: BarcodeFormat.qrCode,
      text: text,
      bytes: Uint8List.fromList(text.codeUnits),
      position: const BarcodePosition(
        topLeft: Offset.zero,
        topRight: Offset(100, 0),
        bottomRight: Offset(100, 100),
        bottomLeft: Offset(0, 100),
      ),
    ),
  ],
  imageSize: const Size(640, 480),
  time: DateTime(2026),
);

/// شاشة مسح QR لمزامنة الأجهزة: نتيجة المسح تعود للمستدعي، والقراءات
/// العرضية تُتجاهل، ورفض إذن الكاميرا يعرض بديل الرمز اليدوي.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final dir = await Directory.systemTemp.createTemp('sync_scanner_test');
    PathProviderPlatform.instance = _FakePathProvider(dir.path);
    await GetStorage.init();
  });

  tearDown(Get.reset);

  testWidgets('رمز غرفة صالح يغلق شاشة المسح ويعيد النص الخام', (tester) async {
    String? popped;
    await _openScanner(tester, (value) => popped = value);
    const roomCode = 'alquranalkareem://sync?room=ROOM-1234';

    Get.find<SyncScannerController>().onDetect(_qrCapture(roomCode));
    // نبضة الالتقاط ثم مهلة العودة (320ms) ثم انتقال إغلاق المسار.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(popped, roomCode);
    expect(find.byType(SyncScannerScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('قراءة ليست رمز غرفة تُتجاهل وتبقي الشاشة مفتوحة', (
    tester,
  ) async {
    String? popped;
    await _openScanner(tester, (value) => popped = value);

    Get.find<SyncScannerController>().onDetect(_qrCapture('hello'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(popped, isNull);
    expect(find.byType(SyncScannerScreen), findsOneWidget);

    Get.back();
    await tester.pumpAndSettle();
  });

  testWidgets('رفض إذن الكاميرا يعرض بديل الرمز اليدوي', (tester) async {
    String? popped;
    await _openScanner(tester, (value) => popped = value);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('cameraPermissionDenied'), findsOneWidget);
    expect(popped, isNull);
    expect(tester.takeException(), isNull);
  });
}
