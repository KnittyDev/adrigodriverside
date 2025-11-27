import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'services/local_notification_service.dart';
import 'homepage.dart';
import 'main.dart';

class FCMService {
  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  
  // Callback for ride request notifications
  static Function()? _onRideRequestReceived;
  
  // Set callback for ride request notifications
  static void setOnRideRequestReceived(Function()? callback) {
    _onRideRequestReceived = callback;
    debugPrint('📱 Ride request callback set: ${callback != null ? 'enabled' : 'disabled'}');
  }
  
  // Request notification permission
  static Future<bool> requestPermission() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );
    
    debugPrint('Notification permission status: ${settings.authorizationStatus}');
    return settings.authorizationStatus == AuthorizationStatus.authorized;
  }
  
  // Get FCM token
  static Future<String?> getToken() async {
    try {
      final token = await _messaging.getToken();
      debugPrint('FCM Token: $token');
      return token;
    } catch (e) {
      debugPrint('Error getting FCM token: $e');
      return null;
    }
  }
  
  // Save FCM token to Supabase
  static Future<bool> saveTokenToDatabase(String token) async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) {
        debugPrint('❌ No authenticated user found');
        return false;
      }
      
      // Validate token format
      if (token.isEmpty || token.length < 10) {
        debugPrint('❌ Invalid FCM token format: $token');
        return false;
      }
      
      debugPrint('💾 Saving FCM token to database for user: ${user.id}');
      debugPrint('🔑 Token preview: ${token.substring(0, 20)}...');
      
      // Try to update the FCM token
      try {
        await Supabase.instance.client
            .from('profiles')
            .update({
              'fcm_token': token
            })
            .eq('id', user.id);
        
        debugPrint('✅ FCM token saved successfully to database');
        return true;
      } catch (updateError) {
        debugPrint('❌ Error updating FCM token: $updateError');
        return false;
      }
    } catch (e) {
      debugPrint('❌ Error saving FCM token: $e');
      return false;
    }
  }
  
  // Initialize FCM and save token
  static Future<bool> initializeAndSaveToken() async {
    try {
      debugPrint('🚀 Initializing FCM service...');
      
      // Initialize local notifications first
      final localNotificationsInitialized = await LocalNotificationService.initialize();
      if (!localNotificationsInitialized) {
        debugPrint('❌ Local notifications initialization failed');
        return false;
      }
      
      debugPrint('✅ Local notifications initialized');
      
      // Request permission
      final hasPermission = await requestPermission();
      if (!hasPermission) {
        debugPrint('❌ Notification permission denied');
        return false;
      }
      
      debugPrint('✅ Notification permission granted');
      
      // Get token
      final token = await getToken();
      if (token == null) {
        debugPrint('❌ Failed to get FCM token');
        return false;
      }
      
      debugPrint('✅ FCM token obtained');
      
      // Save to database
      final saved = await saveTokenToDatabase(token);
      if (!saved) {
        debugPrint('❌ Failed to save FCM token to database');
        return false;
      }
      
      debugPrint('🎉 FCM initialized and token saved successfully');
      return true;
    } catch (e) {
      debugPrint('❌ Error initializing FCM: $e');
      return false;
    }
  }
  
  // Listen for token refresh
  static void listenForTokenRefresh() {
    _messaging.onTokenRefresh.listen((newToken) async {
      debugPrint('FCM token refreshed: $newToken');
      await saveTokenToDatabase(newToken);
    });
  }
  
  // Setup foreground message handling
  static void setupForegroundMessageHandling() {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      debugPrint('📱 Received foreground message: ${message.messageId}');
      debugPrint('📱 Message data: ${message.data}');
      debugPrint('📱 Message notification: ${message.notification?.title}');
      debugPrint('📱 Message body: ${message.notification?.body}');

      // Handle different message types
      if (message.data['type'] == 'ride_request') {
        debugPrint('🚗 New ride request notification received');
        debugPrint('🚗 Ride ID: ${message.data['rideId']}');
        debugPrint('🚗 Pickup: ${message.data['pickupAddress']}');
        debugPrint('🚗 Destination: ${message.data['destinationAddress']}');
        debugPrint('🚗 Fare: €${message.data['fare']}');
        debugPrint('🚗 Distance: ${message.data['distance']}km');
        debugPrint('🚗 Rider Name: ${message.data['riderName']}');
        
        // Show local notification for ride request
        await LocalNotificationService.showRideRequestNotification(
          rideId: message.data['rideId'] ?? '',
          pickupAddress: message.data['pickupAddress'] ?? '',
          destinationAddress: message.data['destinationAddress'] ?? '',
          fare: message.data['fare'] ?? '0',
          distance: message.data['distance'] ?? '0',
          riderName: message.data['riderName'],
        );
        
        // Play custom sound for new ride requests
        _playNotificationSound();
        
        // Trigger callback to refresh homepage
        if (_onRideRequestReceived != null) {
          debugPrint('🔄 Triggering homepage refresh callback');
          _onRideRequestReceived!();
        }
      } else if (message.data['type'] == 'driver_message') {
        debugPrint('💬 Driver message notification received');
        
        // Show local notification for driver message
        await LocalNotificationService.showNotification(
          title: message.notification?.title ?? 'Driver Message',
          body: message.notification?.body ?? 'You have a new message',
          payload: 'driver_message',
        );
        
        // Play custom sound for driver messages
        _playNotificationSound();
      }
    });
  }
  
  // Play notification sound
  static void _playNotificationSound() async {
    try {
      debugPrint('🔊 Playing notification sound: new.mp3');
      final player = AudioPlayer();
      await player.play(AssetSource('sounds/new.mp3'));
      debugPrint('✅ Notification sound played successfully');
    } catch (e) {
      debugPrint('❌ Error playing notification sound: $e');
    }
  }
  
  // Navigate to homepage
  static void _navigateToHomePage() {
    _navigateToHomePageWithRetry();
  }
  
  static void _navigateToHomePageWithRetry({int retryCount = 0}) {
    if (retryCount > 5) {
      debugPrint('❌ Failed to navigate after 5 retries');
      return;
    }
    
    if (navigatorKey.currentContext != null && navigatorKey.currentState != null) {
      debugPrint('✅ Navigating to homepage from FCM (attempt ${retryCount + 1})');
      navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const HomePage()),
        (route) => false,
      );
    } else {
      debugPrint('⏳ Navigator not ready yet, retrying in 200ms...');
      Future.delayed(const Duration(milliseconds: 200), () {
        _navigateToHomePageWithRetry(retryCount: retryCount + 1);
      });
    }
  }
  
  // Setup background message handling
  static void setupBackgroundMessageHandling() {
    // Background message handler is already set up in main.dart
    debugPrint('📱 Background message handling is set up in main.dart');
    
    // Listen for background messages
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) async {
      debugPrint('📱 App opened from background notification: ${message.messageId}');
      debugPrint('📱 Message data: ${message.data}');
      
      if (message.data['type'] == 'ride_request') {
        debugPrint('🚗 New ride request notification opened from background');
        debugPrint('🚗 Ride ID: ${message.data['rideId']}');
        debugPrint('🚗 Rider Name: ${message.data['riderName']}');
        
        // Navigate to homepage
        _navigateToHomePage();
        
        // Trigger callback to refresh homepage
        if (_onRideRequestReceived != null) {
          debugPrint('🔄 Triggering homepage refresh callback');
          _onRideRequestReceived!();
        }
      } else if (message.data['type'] == 'driver_message') {
        debugPrint('💬 Driver message notification opened from background');
        
        // Handle navigation to chat page if needed
        // For now, just navigate to homepage
        _navigateToHomePage();
      }
    });
  }
}
