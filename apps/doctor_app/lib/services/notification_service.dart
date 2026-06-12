import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter/foundation.dart';
import 'package:clinic_domain/models/appointment.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;

  Future<void> init() async {
    if (_isInitialized) return;

    tz.initializeTimeZones();

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings initializationSettingsIOS =
        DarwinInitializationSettings(
          requestSoundPermission: true,
          requestBadgePermission: true,
          requestAlertPermission: true,
        );

    const InitializationSettings initializationSettings =
        InitializationSettings(
          android: initializationSettingsAndroid,
          iOS: initializationSettingsIOS,
        );

    // Depending on the version, initialize may require parameters or not
    await _flutterLocalNotificationsPlugin.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        // Handle notification tapped logic here, e.g. navigating to Queue screen
        debugPrint('Notification clicked: ${response.payload}');
      },
    );

    _isInitialized = true;
  }

  Future<void> scheduleAppointmentNotification(Appointment appointment) async {
    if (appointment.id == null) return;
    final notificationId = appointment.id.hashCode & 0x7fffffff;

    // Parse the date (YYYY-MM-DD) and time (HH:MM) to create a target DateTime
    try {
      final dateParts = appointment.appointmentDate.split('-');
      final timeParts = appointment.appointmentTime.split(':');

      if (dateParts.length == 3 && timeParts.length == 2) {
        final year = int.parse(dateParts[0]);
        final month = int.parse(dateParts[1]);
        final day = int.parse(dateParts[2]);
        final hour = int.parse(timeParts[0]);
        final minute = int.parse(timeParts[1]);

        final appointmentDateTime = DateTime(year, month, day, hour, minute);
        final tzDateTime = tz.TZDateTime.from(appointmentDateTime, tz.local);

        // Schedule notification 30 minutes before the appointment
        final notifyTime = tzDateTime.subtract(const Duration(minutes: 30));

        // Only schedule if the notification time is in the future
        if (notifyTime.isAfter(tz.TZDateTime.now(tz.local))) {
          await _flutterLocalNotificationsPlugin.zonedSchedule(
            id: notificationId,
            title: 'Upcoming Appointment',
            body:
                'You have an appointment scheduled for ${appointment.appointmentTime}.',
            scheduledDate: notifyTime,
            notificationDetails: const NotificationDetails(
              android: AndroidNotificationDetails(
                'clinic_appointment_channel',
                'Appointments',
                channelDescription:
                    'Notifications for upcoming clinic appointments',
                importance: Importance.max,
                priority: Priority.high,
              ),
              iOS: DarwinNotificationDetails(),
            ),
            androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
            matchDateTimeComponents: DateTimeComponents.time,
            payload: appointment.id.toString(),
          );
        }
      }
    } catch (e) {
      debugPrint('Error scheduling notification: $e');
    }
  }

  Future<void> cancelAppointmentNotification(String appointmentId) async {
    final notificationId = appointmentId.hashCode & 0x7fffffff;
    await _flutterLocalNotificationsPlugin.cancel(id: notificationId);
  }
}
