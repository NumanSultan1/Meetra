import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';

/// System notifications for messages, calls and session reminders.
///
/// The plugin has no web implementation, so on web (or if setup failed)
/// every call is a quiet no-op instead of an unhandled async error.
class NotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> initialize() async {
    if (kIsWeb || _ready) return;

    // Android 13+ asks for permission at runtime. A refusal is fine: the app
    // still works, the user just gets in-app banners only.
    try {
      await Permission.notification.request();
    } catch (e) {
      debugPrint('Notification permission request failed: $e');
    }

    const initializationSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      ),
    );

    await _notificationsPlugin.initialize(initializationSettings);
    _ready = true;
  }

  static Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_ready) return;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        // The id stays the same so existing installs keep the user's channel
        // settings; only the visible name changes.
        'studysync_notification_channel',
        'Meetra alerts',
        channelDescription: 'Messages, calls and study session reminders',
        importance: Importance.max,
        priority: Priority.high,
        showWhen: true,
        playSound: true,
        color: Color(0xFF7C5CFF),
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    try {
      await _notificationsPlugin.show(id, title, body, details, payload: payload);
    } catch (e) {
      debugPrint('Showing notification failed: $e');
    }
  }
}
