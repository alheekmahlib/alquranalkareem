// عميل الشبكة انتقل إلى الحزمة المشتركة `network_kit`، وهذا الملف يُبقي
// الاستيرادات القائمة تعمل كما هي.
import 'package:network_kit/network_kit.dart';

import '../utils/constants/api_constants.dart';

export 'package:network_kit/network_kit.dart'
    show ApiClient, ApiClientConfig, HttpMethod;

/// يضبط [ApiClient] بإعدادات التطبيق. يُستدعى في `main` وفي كل مدخل يعمل
/// في isolate منفصل (مثل مهمة الخلفية headless)، لأنه لا يرث إعداد `main`.
void configureAppApiClient() =>
    ApiClient.configure(const ApiClientConfig(baseUrl: ApiConstants.baseUrl));
