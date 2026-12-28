import UIKit
import Flutter
import background_downloader

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if #available(iOS 10.0, *) {
       UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    }
    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // التطبيق يعمل بنظام UIScene؛ تمرير أحداث جلسة التحميل في الخلفية يسمح
  // لـ URLSession بالاتصال مجددًا حين يوقظ iOS التطبيق لإكمال تحميل
  // (network_kit / background_downloader).
  override func application(
    _ application: UIApplication,
    handleEventsForBackgroundURLSession identifier: String,
    completionHandler: @escaping () -> Void
  ) {
    if BDPlugin.handleEventsForBackgroundURLSession(
      identifier: identifier,
      completionHandler: completionHandler
    ) {
      return
    }
    super.application(
      application,
      handleEventsForBackgroundURLSession: identifier,
      completionHandler: completionHandler
    )
  }
}