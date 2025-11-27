import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'auth_wrapper.dart';
import 'onboarding_page.dart';
import 'firebase_options.dart';
import 'services/local_notification_service.dart';
import 'homepage.dart';
import 'ride_request_service.dart';

// Global navigator key for navigation from anywhere
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

// Notification channel for ride requests
const AndroidNotificationChannel rideRequestChannel = AndroidNotificationChannel(
  'ride_requests', // <-- SUPABASE FUNCTION İLE TAMAMEN AYNI OLMALI
  'Ride Requests', // <-- Kullanıcıya görünecek ad
  description: 'Channel for new ride request notifications.', // <-- Açıklama
  importance: Importance.max, // <-- Yüksek öncelik
  playSound: true,
);

// Background message handler
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  
  // Initialize Supabase in background
  await Supabase.initialize(
    url: 'https://vfidktrpdtislgkxotfc.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZmaWRrdHJwZHRpc2xna3hvdGZjIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjAyMjAwMjUsImV4cCI6MjA3NTc5NjAyNX0.OULAe61GLi3a2RJEQ7qLalFJPXtfHCW1ZAkMRLK8z3s',
  );
  
  print('📱 Background message received: ${message.messageId}');
  print('📱 Background message data: ${message.data}');
  print('📱 Background message notification: ${message.notification?.title}');
  print('📱 Background message body: ${message.notification?.body}');
  
  // Initialize local notifications in background
  await LocalNotificationService.initialize();
  
  // Handle notification sound in background
  if (message.data['type'] == 'ride_request') {
    print('🚗 New ride request notification received in background');
    print('🚗 Ride ID: ${message.data['rideId']}');
    print('🚗 Pickup: ${message.data['pickupAddress']}');
    print('🚗 Destination: ${message.data['destinationAddress']}');
    print('🚗 Fare: €${message.data['fare']}');
    print('🚗 Rider Name: ${message.data['riderName']}');
    
    // Show local notification in background
    await LocalNotificationService.showRideRequestNotification(
      rideId: message.data['rideId'] ?? '',
      pickupAddress: message.data['pickupAddress'] ?? '',
      destinationAddress: message.data['destinationAddress'] ?? '',
      fare: message.data['fare'] ?? '0',
      distance: message.data['distance'] ?? '0',
      riderName: message.data['riderName'],
    );
    
    // Note: Audio playback in background is limited, but notification will show
  } else if (message.data['type'] == 'driver_message') {
    print('💬 Driver message notification received in background');
    
    // Show local notification for driver message
    await LocalNotificationService.showNotification(
      title: message.notification?.title ?? 'Driver Message',
      body: message.notification?.body ?? 'You have a new message',
      payload: 'driver_message',
    );
    
    // Note: Audio playback in background is limited, but notification will show
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  
  // Set up background message handler
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  
  // Set foreground notification presentation options
  await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
    alert: true,
    badge: true,
    sound: true,
  );
  
  // Initialize Flutter Local Notifications
  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();
  
  // Create notification channel for Android 8+
  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(rideRequestChannel);
  
  // Check if app was opened from a notification (when app was terminated)
  // This will be handled in _MyAppState after app is fully initialized
  
  await Supabase.initialize(
    url: 'https://vfidktrpdtislgkxotfc.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZmaWRrdHJwZHRpc2xna3hvdGZjIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjAyMjAwMjUsImV4cCI6MjA3NTc5NjAyNX0.OULAe61GLi3a2RJEQ7qLalFJPXtfHCW1ZAkMRLK8z3s',
  );
  
  // Initialize EasyLocalization
  await EasyLocalization.ensureInitialized();
  
  // Get saved language preference or use device locale
  final prefs = await SharedPreferences.getInstance();
  final savedLocaleCode = prefs.getString('selected_locale');
  
  // Get device locale
  final deviceLocale = WidgetsBinding.instance.platformDispatcher.locale;
  
  // Determine which locale to use
  Locale? initialLocale;
  if (savedLocaleCode != null && savedLocaleCode.isNotEmpty) {
    // Parse saved locale (format: "en", "tr", or "sr_ME")
    if (savedLocaleCode.contains('_')) {
      final parts = savedLocaleCode.split('_');
      initialLocale = Locale(parts[0], parts[1]);
    } else {
      initialLocale = Locale(savedLocaleCode);
    }
  } else {
    // Use device locale, fallback to supported locales
    final deviceLocaleCode = deviceLocale.languageCode;
    
    if (deviceLocaleCode == 'tr') {
      initialLocale = Locale('tr');
    } else if (deviceLocaleCode == 'sr') {
      // Check if it's Montenegro or general Serbian
      if (deviceLocale.countryCode == 'ME') {
        initialLocale = Locale('sr', 'ME');
      } else {
        initialLocale = Locale('sr');
      }
    } else {
      initialLocale = Locale('en'); // Default to English
    }
    
    // Save the detected locale as preference
    final localeString = initialLocale.countryCode != null 
        ? '${initialLocale.languageCode}_${initialLocale.countryCode}'
        : initialLocale.languageCode;
    await prefs.setString('selected_locale', localeString);
  }
  
  runApp(
    EasyLocalization(
      supportedLocales: const [
        Locale('en'),
        Locale('tr'),
        Locale('sr'),
        Locale('sr', 'ME'),
      ],
      path: 'assets/translations',
      fallbackLocale: const Locale('en'),
      startLocale: initialLocale,
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool _isOnboardingCompleted = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _checkOnboardingStatus();
    _setupNotificationHandlers();
    _handleInitialMessage();
    _setupFCMNotificationHandlers();
  }
  
  void _setupFCMNotificationHandlers() {
    debugPrint('🔔 Setting up FCM notification handlers...');
    
    // Set up FCM notification tap handler (for when app is in background)
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) async {
      debugPrint('📱 ========== FCM NOTIFICATION TAPPED ==========');
      debugPrint('📱 App opened from background notification: ${message.messageId}');
      debugPrint('📱 Message data: ${message.data}');
      debugPrint('📱 Message notification: ${message.notification?.title}');
      debugPrint('📱 Message notification body: ${message.notification?.body}');
      
      if (message.data['type'] == 'ride_request') {
        debugPrint('🚗 New ride request notification opened from background');
        debugPrint('🚗 Ride ID: ${message.data['rideId']}');
        
        // Wait a bit for app to be ready, then navigate
        Future.delayed(const Duration(milliseconds: 500), () {
          _handleNotificationNavigation(message);
        });
      } else {
        debugPrint('⚠️ Unknown notification type: ${message.data['type']}');
      }
    });
    
    debugPrint('✅ FCM notification handlers set up successfully');
  }
  
  Future<void> _handleInitialMessage() async {
    debugPrint('🔍 Checking for initial message (app terminated state)...');
    
    // Check if app was opened from a notification (when app was terminated)
    final RemoteMessage? initialMessage = await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      debugPrint('📱 ========== APP OPENED FROM TERMINATED STATE ==========');
      debugPrint('📱 App opened from terminated state via notification');
      debugPrint('📱 Initial message data: ${initialMessage.data}');
      debugPrint('📱 Initial message notification: ${initialMessage.notification?.title}');
      
      // Wait for app to be fully initialized, then navigate
      Future.delayed(const Duration(milliseconds: 1000), () {
        _handleNotificationNavigation(initialMessage);
      });
    } else {
      debugPrint('ℹ️ No initial message found');
    }
  }
  
  void _handleNotificationNavigation(RemoteMessage message) {
    debugPrint('📱 ========== HANDLING NOTIFICATION NAVIGATION ==========');
    debugPrint('📱 Handling notification navigation: ${message.data}');
    debugPrint('📱 Message type: ${message.data['type']}');
    
    if (message.data['type'] == 'ride_request') {
      final rideId = message.data['rideId'];
      debugPrint('📱 Ride ID from message: $rideId');
      
      if (rideId != null) {
        debugPrint('🔔 Opening app for ride request: $rideId');
        
        // Try to navigate with retry mechanism
        _navigateToHomePageWithRetry();
      } else {
        debugPrint('❌ Ride ID is null!');
      }
    } else {
      debugPrint('⚠️ Unknown message type: ${message.data['type']}');
    }
  }
  
  void _navigateToHomePageWithRetry({int retryCount = 0}) {
    debugPrint('🔔 Attempting to navigate to homepage (attempt ${retryCount + 1}/6)');
    debugPrint('🔔 Navigator key current: ${navigatorKey.currentState != null}');
    debugPrint('🔔 Navigator context current: ${navigatorKey.currentContext != null}');
    
    if (retryCount > 5) {
      debugPrint('❌ Failed to navigate after 5 retries');
      return;
    }
    
    if (navigatorKey.currentContext != null && navigatorKey.currentState != null) {
      debugPrint('✅ Navigator is ready! Navigating to homepage...');
      try {
        navigatorKey.currentState?.pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const HomePage()),
          (route) => false,
        );
        debugPrint('✅ Navigation successful!');
      } catch (e) {
        debugPrint('❌ Navigation error: $e');
      }
    } else {
      debugPrint('⏳ Navigator not ready yet, retrying in 200ms...');
      Future.delayed(const Duration(milliseconds: 200), () {
        _navigateToHomePageWithRetry(retryCount: retryCount + 1);
      });
    }
  }
  
  void _setupNotificationHandlers() {
    // Set up notification tap handler
    LocalNotificationService.setOnNotificationTapped((payload, actionId) {
      debugPrint('🔔 Notification tapped in app: $payload, action: $actionId');
      _handleNotificationTap(payload, actionId);
    });
  }
  
  void _handleNotificationTap(String? payload, String? actionId) {
    if (payload == null) return;
    
    if (payload.startsWith('ride_request:')) {
      final rideId = payload.split(':')[1];
      debugPrint('🔔 Opening app for ride request: $rideId');
      
      // Navigate to homepage after app is ready
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (navigatorKey.currentContext != null) {
          // Navigate to homepage
          navigatorKey.currentState?.pushAndRemoveUntil(
            MaterialPageRoute(builder: (context) => const HomePage()),
            (route) => false,
          );
          
          // Handle action if any
          if (actionId == 'accept') {
            _handleAcceptRide(rideId);
          } else if (actionId == 'reject') {
            _handleRejectRide(rideId);
          }
        }
      });
    }
  }
  
  Future<void> _handleAcceptRide(String rideId) async {
    debugPrint('✅ Accepting ride from notification: $rideId');
    try {
      final success = await RideRequestService().acceptRideRequest(rideId);
      if (success) {
        debugPrint('✅ Ride accepted successfully from notification');
        // Cancel the notification
        LocalNotificationService.cancelNotification(rideId.hashCode.abs() % 2147483647);
      } else {
        debugPrint('❌ Failed to accept ride from notification');
      }
    } catch (e) {
      debugPrint('❌ Error accepting ride from notification: $e');
    }
  }
  
  Future<void> _handleRejectRide(String rideId) async {
    debugPrint('❌ Rejecting ride from notification: $rideId');
    try {
      final success = await RideRequestService().rejectRideRequest(rideId);
      if (success) {
        debugPrint('✅ Ride rejected successfully from notification');
        // Cancel the notification
        LocalNotificationService.cancelNotification(rideId.hashCode.abs() % 2147483647);
      } else {
        debugPrint('❌ Failed to reject ride from notification');
      }
    } catch (e) {
      debugPrint('❌ Error rejecting ride from notification: $e');
    }
  }

  Future<void> _checkOnboardingStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final onboardingCompleted = prefs.getBool('onboarding_completed') ?? false;
    
    if (mounted) {
      setState(() {
        _isOnboardingCompleted = onboardingCompleted;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return MaterialApp(
        debugShowCheckedModeBanner: false, // Hide Flutter debug banner
        home: Scaffold(
          body: Center(
            child: CircularProgressIndicator(
              color: const Color(0xFF99CFCF),
            ),
          ),
        ),
      );
    }

    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Adrigo+',
      debugShowCheckedModeBanner: false, // Hide Flutter debug banner
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF99CFCF),
          primary: const Color(0xFF99CFCF),
        ),
        useMaterial3: true,
      ),
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      home: _isOnboardingCompleted ? const AuthWrapper() : const OnboardingPage(),
    );
  }
}

