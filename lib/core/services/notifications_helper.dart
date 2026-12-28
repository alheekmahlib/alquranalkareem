import 'dart:developer' show log;

import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:awesome_notifications_schedules/awesome_notifications_schedules.dart';
import 'package:flutter/material.dart' show Colors;
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import '../../presentation/screens/adhkar/controller/adhkar_controller.dart';
import '../../presentation/screens/books/books.dart';
import '../../presentation/screens/quran_page/quran.dart';
import '../widgets/local_notification/controller/local_notifications_controller.dart';

class NotifyHelper {
  Future<void> scheduledNotification({
    required int reminderId,
    required String title,
    required String summary,
    required String body,
    required bool isRepeats,
    DateTime? time,
    Map<String, String?>? payload,
  }) async {
    String localTimeZone = await AwesomeNotifications()
        .getLocalTimeZoneIdentifier();

    log('reminderId: $reminderId');
    AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: reminderId,
        groupKey: 'notifications_channel_ak_notification_group',
        channelKey: 'notifications_channel_ak_notification',
        actionType: ActionType.Default,
        title: title,
        summary: summary,
        body: body,
        payload: payload,
        customSound: 'resource://raw/notification',
        wakeUpScreen: true,
        badge: LocalNotificationsController.instance.unreadCount,
      ),
      extensions: [
        time != null
            ? NotificationCalendar.fromDate(date: time, repeats: isRepeats)
            : NotificationInterval(
                interval: const Duration(minutes: 2),
                timeZone: localTimeZone,
                repeats: false,
              ),
      ],
    );
    log('Scheduled Notification: $title', name: 'NotifyHelper');
  }

  static void initAwesomeNotifications() {
    AwesomeNotifications().initialize(
      'resource://drawable/ic_notification',
      [
        NotificationChannel(
          channelGroupKey: 'notifications_channel_ak_notification_group',
          channelKey: 'notifications_channel_ak_notification',
          channelName: 'Reminder Notifications',
          channelDescription: 'Notification channel for Reminder',
          ledColor: Colors.white,
          importance: NotificationImportance.Max,
          playSound: true,
          // Ensure the audio file exists in res/raw and is correctly named
          soundSource: 'resource://raw/notification',
        ),
      ],
      channelGroups: [
        NotificationChannelGroup(
          channelGroupKey: 'notifications_channel_ak_notification_group',
          channelGroupName: 'Reminder Notifications',
        ),
      ],
      debug: false,
    );
    log('Awesome Notifications Initialized', name: 'NotifyHelper');
  }

  Future<void> notificationBadgeListener() async {
    await AwesomeNotifications().getGlobalBadgeCounter().then((_) async {
      await AwesomeNotifications().setGlobalBadgeCounter(
        LocalNotificationsController.instance.unreadCount,
      );
    });
  }

  /// عرض إشعار **فوري** بدون جدولة.
  ///
  /// أنظف من [scheduledNotification] لحالات "وصل رد جديد الآن" حيث لا نحتاج
  /// لأي تأخير زمني. يعيد استخدام نفس القناة الموجودة.
  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    String? summary,
    Map<String, String?>? payload,
  }) async {
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: id,
        groupKey: 'notifications_channel_ak_notification_group',
        channelKey: 'notifications_channel_ak_notification',
        actionType: ActionType.Default,
        title: title,
        summary: summary,
        body: body,
        payload: payload,
        customSound: 'resource://raw/notification',
        wakeUpScreen: true,
        badge: LocalNotificationsController.instance.unreadCount,
      ),
      // بدون schedule = عرض فوري مباشر
    );
    log('Notification shown: $title', name: 'NotifyHelper');
  }

  Future<void> cancelNotification(int notificationId) {
    log('Notification ID $notificationId was cancelled', name: 'NotifyHelper');
    return AwesomeNotificationsSchedules().cancelSchedule(notificationId);
  }

  Future<void> requistPermissions() async {
    await AwesomeNotifications().isNotificationAllowed().then((
      isAllowed,
    ) async {
      if (!isAllowed) {
        // Get.dialog(
        //     const Text('please allow us to send you helpfull notifications'));
        // This is just a basic example. For real apps, you must show some
        // friendly dialog box before call the request method.
        // This is very important to not harm the user experience
        await AwesomeNotifications().requestPermissionToSendNotifications(
          // سلوك 0.12.1: فتح الإعدادات إن كان الإذن مرفوضًا مسبقًا.
          openSettingsWhenDenied: true,
        );
      }
    });
  }

  void setNotificationsListeners() {
    // Only after at least the action method is set, the notification events are delivered
    AwesomeNotifications().setListeners(
      onActionReceivedMethod: onActionReceivedMethod,
      onNotificationCreatedMethod: onNotificationCreatedMethod,
      onNotificationDisplayedMethod: onNotificationDisplayedMethod,
      onDismissActionReceivedMethod: onDismissActionReceivedMethod,
    );
  }

  /// Use this method to detect when a new notification or a schedule is created
  @pragma("vm:entry-point")
  static Future<void> onNotificationCreatedMethod(
    ReceivedNotification receivedNotification,
  ) async {
    log(
      'Notification Created: ${receivedNotification.title}',
      name: 'NotifyHelper',
    );
  }

  /// Use this method to detect every time that a new notification is displayed
  @pragma("vm:entry-point")
  static Future<void> onNotificationDisplayedMethod(
    ReceivedNotification receivedNotification,
  ) async {
    log(
      'notificationDisplayed 2: ${receivedNotification.body}',
      name: 'NotifyHelper',
    );
    // log('audioPlayer.allowsExternalPlayback : ${PrayersNotificationsCtrl.instance.state.adhanPlayer.allowsExternalPlayback}',
    //     name: 'NotifyHelper');
    // if (prayerList.contains(receivedNotification.title!) ||
    //     receivedNotification.payload?['sound_type'] == 'sound') {
    //   await PrayersNotificationsCtrl.instance
    //       .fullAthanForIos(receivedNotification);
    // }
    if (receivedNotification.payload?['sound_type'] == 'sound') {
      // playAudio(receivedNotification.id, receivedNotification.title,
      //     receivedNotification.body);
    }
  }

  /// Use this method to detect if the user dismissed a notification
  @pragma("vm:entry-point")
  static Future<void> onDismissActionReceivedMethod(
    ReceivedAction receivedAction,
  ) async {
    log('Notification Dismessed: ${receivedAction.body}', name: 'NotifyHelper');
    // notiCtrl.state.adhanPlayer.stop();
  }

  /// Use this method to detect when the user taps on a notification or action button
  @pragma("vm:entry-point")
  static Future<void> onActionReceivedMethod(
    ReceivedAction receivedAction,
  ) async {
    log(
      'Received Action: ${receivedAction.body} Received Action ID: ${receivedAction.id}',
      name: 'NotifyHelper',
    );
    // هضم القراءة الذكية — التوجيه بالحمولة قبل مسار الأذكار القائم
    // على مطابقة العنوان (تذكيرات الأذكار بلا حمولة فلا تتأثر).
    if (receivedAction.payload?['type'] == 'reading_digest') {
      await _openReadingDigestTarget(receivedAction);
      return;
    }
    if ('reminders'.tr == receivedAction.title!) {
      AzkarController.instance.onAdhkarNotificationsReceived(
        receivedAction.body!,
      );
    }
  }

  /// يفتح وجهة هضم القراءة: المصحف عند آخر صفحة (القرآن/الختمة)
  /// أو الكتاب المحفوظ في الحمولة.
  static Future<void> _openReadingDigestTarget(
    ReceivedAction receivedAction,
  ) async {
    try {
      final payload = receivedAction.payload;
      if (payload?['target'] == 'book') {
        final bookNumber = int.tryParse(payload?['bookNumber'] ?? '');
        final page = int.tryParse(payload?['page'] ?? '');
        if (bookNumber != null) {
          await BooksController.instance.moveToBookPageByNumber(
            (page ?? 1) - 1,
            bookNumber,
          );
          return;
        }
      }
      final lastReadPage = GetStorage().read('last_page') ?? 1;
      Get.to(() => QuranHome(), transition: Transition.downToUp);
      Future.delayed(const Duration(milliseconds: 300), () {
        QuranController.instance.changeSurahListOnTap(lastReadPage);
      });
    } catch (e) {
      log('reading digest navigation failed: $e', name: 'NotifyHelper');
    }
  }
}
