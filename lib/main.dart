import 'package:flutter/material.dart';
import 'package:workmanager/workmanager.dart';
import 'notification_service.dart';
import 'settings_service.dart';
import 'home_screen.dart';
import 'theme.dart';

const rescheduleTaskName = 'reschedule_water_reminders';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await NotificationService.initialize();
      final settings = await SettingsService.loadSettings();
      if (settings['enabled'] as bool) {
        await NotificationService.scheduleReminders(
          intervalMinutes: settings['intervalMinutes'] as int,
          startHour: settings['startHour'] as int,
          startMinute: settings['startMinute'] as int,
          endHour: settings['endHour'] as int,
          endMinute: settings['endMinute'] as int,
        );
      }
    } catch (_) {}
    return true;
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.initialize();
  await Workmanager().initialize(callbackDispatcher);
  runApp(const WaterReminderApp());
}

class WaterReminderApp extends StatelessWidget {
  const WaterReminderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Su Hatırlatıcısı',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.theme,
      home: const HomeScreen(),
    );
  }
}
