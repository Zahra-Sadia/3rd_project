import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  NotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const String _channelId = 'fort_vault_bill_reminders';

  static bool _timezoneInitialized = false;

  static const NotificationDetails _notificationDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      'Bill Reminders',
      channelDescription: 'Reminders for upcoming bill payments',
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
    ),
  );

  // Initialize Timezone
  static void _initializeTimezone() {
    if (!_timezoneInitialized) {
      tz.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));
      _timezoneInitialized = true;
    }
  }

  // Initialize Notification Service
  // Safe to call on every platform: it does nothing on the web and never
  // stops the app from starting if notifications fail.
  static Future<void> initialize() async {
    if (kIsWeb) return;

    try {
      _initializeTimezone();

      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );

      const initializationSettings = InitializationSettings(
        android: androidSettings,
      );

      await _plugin.initialize(settings: initializationSettings);
    } catch (e) {
      debugPrint('Notification setup error: $e');
    }
  }

  // Request Notification Permission
  static Future<bool> requestPermission() async {
    if (kIsWeb) return false;

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    final result = await androidPlugin?.requestNotificationsPermission();

    return result ?? false;
  }

  // Generate Unique Notification ID
  static int _notificationId(String billId, int reminderType) {
    int hash = 0x811C9DC5;

    for (final unit in billId.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }

    return ((hash * 2) + reminderType) & 0x7FFFFFFF;
  }

  // Schedule Bill Reminders
  static Future<void> scheduleBillReminder({
    required String billId,
    required String billName,
    required DateTime dueDate,
    required double amount,
  }) async {
    if (kIsWeb) return;

    // Ensure timezone is initialized before scheduling
    _initializeTimezone();

    final location = tz.getLocation('Asia/Dhaka');
    final now = tz.TZDateTime.now(location);

    final reminderDates = [
      tz.TZDateTime(location, dueDate.year, dueDate.month, dueDate.day - 1, 9),
      tz.TZDateTime(location, dueDate.year, dueDate.month, dueDate.day, 9),
    ];

    for (int i = 0; i < reminderDates.length; i++) {
      final reminderDate = reminderDates[i];

      if (reminderDate.isAfter(now)) {
        await _plugin.zonedSchedule(
          id: _notificationId(billId, i),
          title: i == 0 ? 'Upcoming Bill Reminder' : 'Bill Due Today!',
          body: '$billName - ৳${amount.toStringAsFixed(2)}',
          scheduledDate: reminderDate,
          notificationDetails: _notificationDetails,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: billId,
        );
      }
    }
  }

  // Cancel Reminders for a Bill
  static Future<void> cancelBillReminder(String billId) async {
    if (kIsWeb) return;

    await _plugin.cancel(id: _notificationId(billId, 0));

    await _plugin.cancel(id: _notificationId(billId, 1));
  }

  // Cancel All Bill Reminders
  static Future<void> cancelAllBillReminders() async {
    if (kIsWeb) return;

    final pending = await _plugin.pendingNotificationRequests();

    for (final notification in pending) {
      if (notification.payload != null) {
        await _plugin.cancel(id: notification.id);
      }
    }
  }

  // Test Notification
  static Future<void> showTestNotification() async {
    if (kIsWeb) return;

    await _plugin.show(
      id: 999999,
      title: 'Fort Vault',
      body: 'Bill notification is working!',
      notificationDetails: _notificationDetails,
    );
  }
}
