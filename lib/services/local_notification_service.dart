import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:typed_data';

class LocalNotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;
  
  // Callback for notification taps
  static Function(String? payload, String? actionId)? _onNotificationTappedCallback;
  
  // Set callback for notification taps
  static void setOnNotificationTapped(Function(String? payload, String? actionId)? callback) {
    _onNotificationTappedCallback = callback;
    debugPrint('🔔 Notification tap callback set: ${callback != null ? 'enabled' : 'disabled'}');
  }

  // Initialize local notifications
  static Future<bool> initialize() async {
    if (_initialized) return true;

    try {
      debugPrint('🔔 Initializing local notifications...');

      // Request notification permission
      final permission = await Permission.notification.request();
      if (!permission.isGranted) {
        debugPrint('❌ Notification permission not granted');
        return false;
      }

      // Android initialization settings
      const AndroidInitializationSettings androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');

      // iOS initialization settings
      const DarwinInitializationSettings iosSettings =
          DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      // Combined initialization settings
      const InitializationSettings initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      // Initialize the plugin
      await _notificationsPlugin.initialize(
        initSettings,
        onDidReceiveNotificationResponse: _onNotificationTapped,
      );

      // Create notification channels for Android
      await _createNotificationChannels();

      _initialized = true;
      debugPrint('✅ Local notifications initialized successfully');
      return true;
    } catch (e) {
      debugPrint('❌ Error initializing local notifications: $e');
      return false;
    }
  }

  // Create notification channels for Android
  static Future<void> _createNotificationChannels() async {
      const AndroidNotificationChannel rideRequestChannel =
          AndroidNotificationChannel(
        'ride_requests',
        'Ride Requests',
        description: 'Notifications for new ride requests',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        showBadge: true,
      );

    await _notificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(rideRequestChannel);
  }

  // Show ride request notification
  static Future<void> showRideRequestNotification({
    required String rideId,
    required String pickupAddress,
    required String destinationAddress,
    required String fare,
    required String distance,
    String? riderName,
  }) async {
    try {
      if (!_initialized) {
        debugPrint('❌ Local notifications not initialized');
        return;
      }

      debugPrint('🔔 Showing local notification for ride: $rideId');

      final AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
        'ride_requests',
        'Ride Requests',
        channelDescription: 'Notifications for new ride requests',
        importance: Importance.max,
        icon: '@mipmap/ic_launcher',
        largeIcon: DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
        playSound: true,
        enableVibration: true,
        vibrationPattern: Int64List.fromList([0, 150, 100, 150, 100, 150, 200, 150, 100, 150]),
        showWhen: true,
        when: null,
        autoCancel: false,
        ongoing: false,
        category: AndroidNotificationCategory.message,
        visibility: NotificationVisibility.public,
        fullScreenIntent: true,
        actions: [
          AndroidNotificationAction(
            'accept',
            'Accept',
            showsUserInterface: true,
          ),
          AndroidNotificationAction(
            'reject',
            'Reject',
            showsUserInterface: true,
          ),
        ],
      );

      const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        badgeNumber: 1,
        categoryIdentifier: 'RIDE_REQUEST',
        threadIdentifier: 'ride_requests',
      );

      final NotificationDetails notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      final String title = '🚗 New Ride Request!';
      final String body = riderName != null
          ? 'From $riderName: $pickupAddress → $destinationAddress (€$fare)'
          : '$pickupAddress → $destinationAddress (€$fare)';

      // Generate a safe notification ID (within 32-bit integer range)
      final int notificationId = rideId.hashCode.abs() % 2147483647; // Max 32-bit int
      
      await _notificationsPlugin.show(
        notificationId,
        title,
        body,
        notificationDetails,
        payload: 'ride_request:$rideId',
      );

      debugPrint('✅ Local notification shown successfully');
    } catch (e) {
      debugPrint('❌ Error showing local notification: $e');
    }
  }

  // Show general notification
  static Future<void> showNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    try {
      if (!_initialized) {
        debugPrint('❌ Local notifications not initialized');
        return;
      }

      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
        'general',
        'General Notifications',
        channelDescription: 'General app notifications',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      );

      const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      final NotificationDetails notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      // Generate a safe notification ID (within 32-bit integer range)
      final int notificationId = DateTime.now().millisecondsSinceEpoch % 2147483647;
      
      await _notificationsPlugin.show(
        notificationId,
        title,
        body,
        notificationDetails,
        payload: payload,
      );

      debugPrint('✅ General notification shown successfully');
    } catch (e) {
      debugPrint('❌ Error showing general notification: $e');
    }
  }

  // Handle notification tap
  static void _onNotificationTapped(NotificationResponse response) {
    debugPrint('🔔 Notification tapped: ${response.payload}');
    debugPrint('🔔 Action ID: ${response.actionId}');
    
    // Trigger callback if set
    if (_onNotificationTappedCallback != null) {
      _onNotificationTappedCallback!(response.payload, response.actionId);
    }
    
    // Also handle directly for immediate actions
    if (response.payload != null) {
      if (response.payload!.startsWith('ride_request:')) {
        final rideId = response.payload!.split(':')[1];
        debugPrint('🔔 Ride request notification tapped: $rideId');
        
        // Import main.dart navigator key (we'll handle this via callback)
        // The callback will handle navigation and actions
      }
    }

    // Handle action buttons
    if (response.actionId != null) {
      debugPrint('🔔 Action button tapped: ${response.actionId}');
      // Action handling is done via callback
    }
  }

  // Cancel all notifications
  static Future<void> cancelAllNotifications() async {
    try {
      await _notificationsPlugin.cancelAll();
      debugPrint('✅ All notifications cancelled');
    } catch (e) {
      debugPrint('❌ Error cancelling notifications: $e');
    }
  }

  // Cancel specific notification
  static Future<void> cancelNotification(int id) async {
    try {
      await _notificationsPlugin.cancel(id);
      debugPrint('✅ Notification $id cancelled');
    } catch (e) {
      debugPrint('❌ Error cancelling notification $id: $e');
    }
  }

  // Get pending notifications
  static Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    try {
      return await _notificationsPlugin.pendingNotificationRequests();
    } catch (e) {
      debugPrint('❌ Error getting pending notifications: $e');
      return [];
    }
  }

  // Check if notifications are enabled
  static Future<bool> areNotificationsEnabled() async {
    try {
      final permission = await Permission.notification.status;
      return permission.isGranted;
    } catch (e) {
      debugPrint('❌ Error checking notification permission: $e');
      return false;
    }
  }

  // Request notification permission
  static Future<bool> requestPermission() async {
    try {
      final permission = await Permission.notification.request();
      return permission.isGranted;
    } catch (e) {
      debugPrint('❌ Error requesting notification permission: $e');
      return false;
    }
  }
}
