import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'l10n.dart';

/// Daily weigh-in reminder.
class Reminders {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static const _id = 1001;
  static bool _ready = false;

  /// Set when the app was opened from the reminder, so the UI can jump
  /// straight to the weigh-in dialog.
  static final ValueNotifier<bool> openWeighIn = ValueNotifier(false);

  static Future<void> init() async {
    if (_ready) return;
    try {
      tzdata.initializeTimeZones();
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (e) {
      debugPrint('Timezone init failed: $e');
    }
    const android = AndroidInitializationSettings('@drawable/ic_stat_lwb');
    // iOS: ask for permission only when the reminder is switched on.
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      settings: const InitializationSettings(android: android, iOS: darwin),
      onDidReceiveNotificationResponse: (r) {
        if (r.payload == 'weigh_in') openWeighIn.value = true;
      },
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true &&
        launch?.notificationResponse?.payload == 'weigh_in') {
      openWeighIn.value = true;
    }
    _ready = true;
  }

  static AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  static IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();

  /// Returns false if the user refused notification permission.
  static Future<bool> requestPermission() async {
    await init();
    final ios = _ios;
    if (ios != null) {
      final ok = await ios.requestPermissions(alert: true, sound: true);
      return ok ?? false;
    }
    final granted = await _android?.requestNotificationsPermission();
    return granted ?? true;
  }

  static Future<void> schedule(int hour, int minute) async {
    await init();
    await _plugin.cancel(id: _id);
    final now = tz.TZDateTime.now(tz.local);
    var at = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
    await _plugin.zonedSchedule(
      id: _id,
      scheduledDate: at,
      title: tr('Time to weigh in'),
      body: tr('Step on the scale and log today\'s weight. Lightweight, baby!'),
      payload: 'weigh_in',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'weigh_in',
          tr('Weigh-in reminder'),
          channelDescription: tr('Daily reminder to log your body weight'),
          importance: Importance.high,
          priority: Priority.high,
          color: Color(0xFFE10600),
        ),
        iOS: DarwinNotificationDetails(presentSound: true),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  static Future<void> cancel() async {
    await init();
    await _plugin.cancel(id: _id);
  }
}
