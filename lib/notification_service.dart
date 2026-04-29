import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

const _snoozeActionId = 'snooze';
const _snoozeNotifId = 9999;

/// Uygulama KAPALI iken bildirim aksiyonunu yakalar (ayrı isolate'te çalışır)
@pragma('vm:entry-point')
void notificationBackgroundHandler(NotificationResponse response) async {
  if (response.actionId == _snoozeActionId) {
    await _scheduleSnoozeNotification();
  }
}

/// 5 dakika sonraya erteleme bildirimi planlar (hem foreground hem background kullanır)
Future<void> _scheduleSnoozeNotification() async {
  tz_data.initializeTimeZones();
  final tzInfo = await FlutterTimezone.getLocalTimezone();
  tz.setLocalLocation(tz.getLocation(tzInfo.identifier));

  final plugin = FlutterLocalNotificationsPlugin();
  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
  await plugin.initialize(const InitializationSettings(android: androidInit));

  final snoozeTime = tz.TZDateTime.now(tz.local).add(const Duration(minutes: 5));

  await plugin.zonedSchedule(
    _snoozeNotifId,
    'Su İçme Zamanı 💧',
    'Erteleme bitti! Şimdi bir bardak su iç.',
    snoozeTime,
    _buildDetails(),
    androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    uiLocalNotificationDateInterpretation:
        UILocalNotificationDateInterpretation.absoluteTime,
  );
}

NotificationDetails _buildDetails() {
  return const NotificationDetails(
    android: AndroidNotificationDetails(
      'water_reminder_v2',
      'Su Hatırlatıcısı',
      channelDescription: 'Düzenli aralıklarla su içme hatırlatmaları',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
      color: Color(0xFF42A5F5),
      enableVibration: true,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('water_drop'),
      actions: [
        AndroidNotificationAction(
          _snoozeActionId,
          '⏰ 5 dk Ertele',
          showsUserInterface: false,
          cancelNotification: true,
        ),
      ],
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: false,
      presentSound: true,
    ),
  );
}

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const _channelId = 'water_reminder_v2';
  static const _channelName = 'Su Hatırlatıcısı';
  static const _channelDesc = 'Düzenli aralıklarla su içme hatırlatmaları';

  static const List<String> _messages = [
    'Su içme vakti! Bir bardak su için.',
    'Hidrate kal! Vücudun sana teşekkür edecek.',
    'Kısa su molası! Hidrasyonu sürdür.',
    'Hatırlatma: Daha iyi odaklanmak için şimdi su için.',
    'Su içmeyi unutma! Sağlıklı kal.',
    'Günlük su hedefine ulaş. Şimdi iç!',
    'Bir bardak su seni tazeleyecek.',
  ];

  static Future<void> initialize() async {
    tz_data.initializeTimeZones();
    final tzInfo = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(tzInfo.identifier));

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    await _plugin.initialize(
      const InitializationSettings(android: androidInit, iOS: iosInit),
      // Uygulama AÇIK iken aksiyon tıklaması
      onDidReceiveNotificationResponse: _onResponse,
      // Uygulama KAPALI iken aksiyon tıklaması
      onDidReceiveBackgroundNotificationResponse: notificationBackgroundHandler,
    );

    // Kanalı açıkça oluştur — telefon ayarlarında görünmesi için gerekli
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDesc,
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
        sound: RawResourceAndroidNotificationSound('water_drop'),
      ),
    );
  }

  static void _onResponse(NotificationResponse response) {
    if (response.actionId == _snoozeActionId) {
      _scheduleSnoozeNotification();
    }
  }

  /// Android bildirim kanalı ayarlarını açar (ses değiştirme için)
  static Future<void> openNotificationChannelSettings() async {
    const channel = MethodChannel('water_reminder/settings');
    try {
      await channel.invokeMethod('openChannelSettings', _channelId);
    } catch (_) {
      const channel = MethodChannel('water_reminder/settings');
      await channel.invokeMethod('openAppSettings');
    }
  }

  static Future<bool> requestPermission() async {
    final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (iosPlugin != null) {
      final granted = await iosPlugin.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      final granted = await androidPlugin.requestNotificationsPermission();
      return granted ?? false;
    }

    return true;
  }

  static Future<bool> canScheduleExact() async {
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin == null) return true;
    return await androidPlugin.canScheduleExactNotifications() ?? false;
  }

  static Future<void> requestExactAlarmPermission() async {
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestExactAlarmsPermission();
  }

  static Future<void> scheduleReminders({
    required int intervalMinutes,
    required int startHour,
    required int startMinute,
    required int endHour,
    required int endMinute,
  }) async {
    await _plugin.cancelAll();

    final now = tz.TZDateTime.now(tz.local);

    final windowMinutes =
        (endHour * 60 + endMinute) - (startHour * 60 + startMinute);
    if (windowMinutes <= 0 || intervalMinutes <= 0) return;

    final notificationsPerDay = (windowMinutes / intervalMinutes).floor();
    if (notificationsPerDay <= 0) return;

    final daysAhead = (60 / notificationsPerDay).ceil().clamp(3, 14);

    final slots = _computeSlots(
      now: now,
      intervalMinutes: intervalMinutes,
      startHour: startHour,
      startMinute: startMinute,
      endHour: endHour,
      endMinute: endMinute,
      daysAhead: daysAhead,
    );

    final capped = slots.take(60).toList();

    for (var i = 0; i < capped.length; i++) {
      await _scheduleOne(id: i, scheduledTime: capped[i]);
    }
  }

  static List<tz.TZDateTime> _computeSlots({
    required tz.TZDateTime now,
    required int intervalMinutes,
    required int startHour,
    required int startMinute,
    required int endHour,
    required int endMinute,
    required int daysAhead,
  }) {
    final slots = <tz.TZDateTime>[];

    for (var day = 0; day < daysAhead; day++) {
      final date = now.add(Duration(days: day));

      var windowStart = tz.TZDateTime(
        tz.local,
        date.year,
        date.month,
        date.day,
        startHour,
        startMinute,
      );
      final windowEnd = tz.TZDateTime(
        tz.local,
        date.year,
        date.month,
        date.day,
        endHour,
        endMinute,
      );

      if (day == 0 && windowStart.isBefore(now)) {
        while (windowStart.isBefore(now)) {
          windowStart = windowStart.add(Duration(minutes: intervalMinutes));
        }
      }

      var cursor = windowStart;
      while (!cursor.isAfter(windowEnd)) {
        slots.add(cursor);
        cursor = cursor.add(Duration(minutes: intervalMinutes));
      }
    }

    return slots;
  }

  static Future<void> _scheduleOne({
    required int id,
    required tz.TZDateTime scheduledTime,
  }) async {
    final message = _messages[id % _messages.length];

    await _plugin.zonedSchedule(
      id,
      'Su İçme Zamanı 💧',
      message,
      scheduledTime,
      _buildDetails(),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  static Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }

  static Future<int> pendingCount() async {
    final pending = await _plugin.pendingNotificationRequests();
    return pending.length;
  }
}
