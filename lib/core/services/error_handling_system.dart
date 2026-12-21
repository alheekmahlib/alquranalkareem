// نظام الأخطاء انتقل إلى الحزمة المشتركة `network_kit`، وهذا الملف يُبقي
// الاستيرادات القائمة تعمل كما هي.
export 'package:network_kit/network_kit.dart'
    show
        DataSource,
        DataSourceExtension,
        ErrorHandler,
        Failure,
        ResponseCode,
        ResponseMessage;
