import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:easy_localization/easy_localization.dart';
import 'rides_page.dart';
import 'profile_page.dart';
import 'wallet_page.dart';
import 'location_service.dart';
import 'driver_settings_page.dart';
import 'sound_service.dart';
import 'chat_page.dart';
import 'ride_request_service.dart';
import 'fcm_service.dart';
import 'package:permission_handler/permission_handler.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  bool isOnline = false;
  int selectedIndex = 0;
  bool isLoading = false;
  bool isLoadingRequests = false;
  List<Map<String, dynamic>> rideRequests = [];
  List<Map<String, dynamic>> activeRides = [];
  int currentActiveRideIndex = 0;
  bool isLoadingActiveRide = false;
  final PageController _activeRidePageController = PageController();
  
  // Edge function queue processing timer
  Timer? _queueProcessingTimer;
  
  // Real-time event timeout timer
  Timer? _realtimeTimeoutTimer;
  DateTime? _lastRealtimeEvent;
  
  // Dedicated realtime channels for homepage
  RealtimeChannel? _rideRequestsChannel;
  RealtimeChannel? _notificationsChannel;
  RealtimeChannel? _messagesChannel;
  
  // Track rejected/accepted request IDs to prevent them from reappearing
  final Set<String> _processedRequestIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDriverStatus();
    _loadActiveRide();
    _loadRideRequests();
    _initializeLocationTracking();
    _setupRealtimeSubscription();
    _initializeFCM();
    _setupRideAcceptedCallback();
    _startQueueProcessing();
  }

  Future<void> _initializeLocationTracking() async {
    try {
      // Check if permissions are already granted
      final locationStatus = await Permission.location.status;
      final backgroundStatus = await Permission.locationAlways.status;
      
      if (locationStatus == PermissionStatus.granted && 
          backgroundStatus == PermissionStatus.granted) {
        // Permissions already granted, start tracking
        debugPrint('Location permissions granted, starting location tracking...');
        final success = await LocationService().startLocationTracking();
        if (success) {
          debugPrint('Location tracking started successfully');
        } else {
          debugPrint('Failed to start location tracking');
        }
      } else {
        // Show permission dialog only if permissions are not granted
        debugPrint('Location permissions not granted, showing dialog...');
        if (mounted) {
          await _showLocationPermissionDialog();
        }
      }
    } catch (e) {
      debugPrint('Error initializing location tracking: $e');
    }
  }

  Future<void> _showLocationPermissionDialog() async {
    if (!mounted) return;
    
    try {
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return AlertDialog(
            title: Text('location_permission_required'.tr()),
            content: Text('location_permission_message'.tr()),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                },
                child: Text('cancel'.tr()),
              ),
              ElevatedButton(
                onPressed: () async {
                  Navigator.of(context).pop();
                  
                  // Request permissions
                  final locationStatus = await Permission.location.request();
                  final backgroundStatus = await Permission.locationAlways.request();
                  
                  if (locationStatus == PermissionStatus.granted && 
                      backgroundStatus == PermissionStatus.granted) {
                    // Try to start location tracking again
                    await LocationService().startLocationTracking();
                    debugPrint('Location permissions granted and tracking started');
                  } else {
                    // Open app settings if permissions are still denied
                    debugPrint('Location permissions denied, opening app settings');
                    await openAppSettings();
                  }
                },
                child: Text('grant_permission'.tr()),
              ),
            ],
          );
        },
      );
    } catch (e) {
      debugPrint('Error showing location permission dialog: $e');
    }
  }

  Future<void> _loadDriverStatus() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        debugPrint('Loading driver status for user: ${user.id}');
        final response = await Supabase.instance.client
            .from('profiles')
            .select('driver_status')
            .eq('id', user.id)
            .single();
        
        debugPrint('Driver status from DB: ${response['driver_status']}');
        
        if (mounted) {
          setState(() {
            isOnline = response['driver_status'] == 'available';
          });
          debugPrint('Driver is online: $isOnline');
        }
      } else {
        debugPrint('No authenticated user found');
      }
    } catch (e) {
      debugPrint('Error loading driver status: $e');
    }
  }

  Future<void> _updateDriverStatus(bool online) async {
    if (isLoading) return;
    
    setState(() {
      isLoading = true;
    });

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        await Supabase.instance.client
            .from('profiles')
            .update({'driver_status': online ? 'available' : 'offline'})
            .eq('id', user.id);
        
        if (mounted) {
          setState(() {
            isOnline = online;
          });
        }

        // Control location tracking based on online status
        if (online) {
          // Start location tracking when going online
          final success = await LocationService().startLocationTracking();
          if (!success && mounted) {
            // Show permission dialog first
            await LocationService.showPermissionDialog(context);
            
            // Try again after permission dialog
            final retrySuccess = await LocationService().startLocationTracking();
            if (!retrySuccess && mounted) {
              // Show battery optimization dialog
              await LocationService.showBatteryOptimizationDialog(context);
            }
          }
        } else {
          // Stop location tracking when going offline
          LocationService().stopLocationTracking();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error_updating_status'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Stop location tracking when widget is disposed
    LocationService().stopLocationTracking();
    
    // Cancel queue processing timer
    _queueProcessingTimer?.cancel();
    
    // Cancel real-time timeout timer
    _realtimeTimeoutTimer?.cancel();
    
    // Cancel realtime subscription
    _cleanupHomeRealtimeChannels();
    
    // Dispose page controller
    _activeRidePageController.dispose();
    
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    debugPrint('App lifecycle state changed: $state');
    
    switch (state) {
      case AppLifecycleState.resumed:
        debugPrint('App resumed - refreshing data...');
        _loadRideRequests();
        _loadActiveRide();
        
        // Reconnect realtime with longer delay to prevent connection issues
        Future.delayed(const Duration(seconds: 3), () {
          if (mounted) {
            debugPrint('Reconnecting realtime after app resume...');
            _setupRealtimeSubscription();
          }
        });
        break;
      case AppLifecycleState.paused:
        debugPrint('App paused - keeping realtime connection alive');
        break;
      case AppLifecycleState.detached:
        debugPrint('App detached - cleaning up realtime');
        _cleanupHomeRealtimeChannels();
        break;
      case AppLifecycleState.inactive:
        debugPrint('App inactive - maintaining realtime connection');
        break;
      case AppLifecycleState.hidden:
        debugPrint('App hidden - maintaining realtime connection');
        break;
    }
  }


  Future<void> _initializeFCM() async {
    try {
      debugPrint('🚀 Initializing FCM service...');
      
      // Request notification permission and save token
      final success = await FCMService.initializeAndSaveToken();
      
      if (success) {
        debugPrint('✅ FCM initialized successfully');
        
        // Setup token refresh listener
        FCMService.listenForTokenRefresh();
        
        // Setup foreground message handling
        FCMService.setupForegroundMessageHandling();
        
        // Setup background message handling
        FCMService.setupBackgroundMessageHandling();
        
        // Setup ride request callback to refresh homepage
        FCMService.setOnRideRequestReceived(() {
          debugPrint('🔄 FCM callback triggered - refreshing homepage');
          if (mounted) {
            _loadRideRequests();
            _loadActiveRide();
          }
        });
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('notifications_enabled_successfully'.tr()),
              backgroundColor: const Color(0xFF99CFCF),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      } else {
        debugPrint('FCM initialization failed');
        // Removed notification failure message
      }
    } catch (e) {
      debugPrint('Error initializing FCM: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error_setting_up_notifications'.tr()}: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _loadActiveRide() async {
    setState(() {
      isLoadingActiveRide = true;
    });

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      debugPrint('=== Loading Active Rides ===');
      debugPrint('Current user ID: ${user.id}');

      // Check for active rides (accepted or in_progress)
      final response = await Supabase.instance.client
          .from('ride_requests')
          .select('*')
          .eq('assigned_driver_id', user.id)
          .inFilter('status', ['accepted', 'in_progress'])
          .order('accepted_at', ascending: false);

      debugPrint('Found ${response.length} active rides for driver ${user.id}');

      // Load message counts and rider names for each ride
      final ridesWithMessageCounts = await Future.wait(
        response.map((ride) async {
          try {
            // Load message count
            final messageResponse = await Supabase.instance.client
                .from('messages')
                .select('id')
                .eq('ride_id', ride['id']);
            
            final count = (messageResponse as List).length;
            
            // Load rider name from profiles table
            String? riderName;
            try {
              final riderId = ride['rider_id'] as String?;
              if (riderId != null) {
                final riderProfile = await Supabase.instance.client
                    .from('profiles')
                    .select('full_name')
                    .eq('id', riderId)
                    .maybeSingle();
                riderName = riderProfile?['full_name'] as String?;
              }
            } catch (e) {
              debugPrint('Error loading rider name for ride ${ride['id']}: $e');
            }
            
            return {
              ...ride,
              'message_count': count,
              'rider_name': riderName,
            };
          } catch (e) {
            debugPrint('Error loading message count for ride ${ride['id']}: $e');
            return {
              ...ride,
              'message_count': 0,
              'rider_name': null,
            };
          }
        }),
      );

      setState(() {
        activeRides = ridesWithMessageCounts;
        // Reset to first ride if current index is out of bounds
        if (currentActiveRideIndex >= ridesWithMessageCounts.length) {
          currentActiveRideIndex = 0;
        }
      });
    } catch (e) {
      debugPrint('Error loading active rides: $e');
      setState(() {
        activeRides = [];
        currentActiveRideIndex = 0;
      });
    } finally {
      setState(() {
        isLoadingActiveRide = false;
      });
    }
  }



  void _cleanupHomeRealtimeChannels() {
    final client = Supabase.instance.client;
    for (final channel in [
      _rideRequestsChannel,
      _notificationsChannel,
      _messagesChannel,
    ]) {
      if (channel != null) {
        try {
          channel.unsubscribe();
          client.removeChannel(channel);
        } catch (e) {
          debugPrint('❌ Error removing realtime channel: $e');
        }
      }
    }
    _rideRequestsChannel = null;
    _notificationsChannel = null;
    _messagesChannel = null;
  }

  void _setupRealtimeSubscription() {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    debugPrint('🔥 Setting up ENHANCED realtime system for Hot Potato...');

    // Clear existing homepage channels first (without affecting other screens)
    _cleanupHomeRealtimeChannels();

    // Wait before setting up subscription
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;

      debugPrint('🔥 Creating enhanced realtime subscription...');
      
      // Start real-time timeout monitoring
      _startRealtimeTimeoutMonitoring();

      // 1. Listen to ride_requests table for assignments and status changes
      _rideRequestsChannel = Supabase.instance.client
          .channel('ride_requests_${user.id}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'ride_requests',
            callback: (payload) {
              final newRecord = payload.newRecord;
              final oldRecord = payload.oldRecord;
              
              // Reset real-time timeout on any event
              _resetRealtimeTimeout();
              
              debugPrint('🔥 RIDE REQUEST UPDATE: ${payload.eventType}');
              debugPrint('🔥 Ride ID: ${newRecord['id'] ?? oldRecord['id']}');
              debugPrint('🔥 Status: ${oldRecord['status']} → ${newRecord['status']}');
              debugPrint('🔥 Assigned Driver: ${oldRecord['assigned_driver_id']} → ${newRecord['assigned_driver_id']}');
              debugPrint('🔥 Current User: ${user.id}');
              
              // Check if this affects current driver
              final oldAssignedDriver = oldRecord['assigned_driver_id'];
              final newAssignedDriver = newRecord['assigned_driver_id'];
              final newStatus = newRecord['status'];
              
              bool shouldUpdate = false;
              String updateReason = '';
              
              // Only show new request notification for actual new assignments
              if (newAssignedDriver == user.id && oldAssignedDriver != user.id && newStatus == 'pending') {
                // New assignment to current driver (only for pending rides)
                shouldUpdate = true;
                updateReason = 'NEW_ASSIGNMENT';
                debugPrint('🎯 NEW RIDE ASSIGNED TO US!');
              } else if (oldAssignedDriver == user.id && newAssignedDriver != user.id) {
                // Assignment removed from current driver
                // Clear from processed list since it's no longer assigned to us
                final rideId = newRecord['id']?.toString() ?? oldRecord['id']?.toString() ?? '';
                if (rideId.isNotEmpty && _processedRequestIds.contains(rideId)) {
                  _processedRequestIds.remove(rideId);
                  debugPrint('🧹 Removed $rideId from processed list (assignment removed)');
                }
                shouldUpdate = true;
                updateReason = 'ASSIGNMENT_REMOVED';
                debugPrint('❌ RIDE ASSIGNMENT REMOVED FROM US');
              } else if (newAssignedDriver == user.id && payload.eventType == PostgresChangeEvent.update && newStatus != 'cancelled') {
                // Update to our assigned ride (but not if cancelled)
                shouldUpdate = true;
                updateReason = 'RIDE_UPDATED';
                debugPrint('🔄 OUR RIDE WAS UPDATED');
              } else if (newStatus == 'cancelled' && oldAssignedDriver == user.id) {
                // Ride was cancelled - just update UI without notification
                shouldUpdate = true;
                updateReason = 'RIDE_CANCELLED';
                debugPrint('❌ OUR RIDE WAS CANCELLED');
              }
              
              if (shouldUpdate && mounted) {
                debugPrint('🔥 Processing realtime update: $updateReason');
                
                // Immediate UI update
                Future.delayed(const Duration(milliseconds: 100), () {
                  if (mounted) {
                    _loadRideRequests();
                    _loadActiveRide();
                    
                    // Show notification only for actual new assignments (not cancellations)
                    if (updateReason == 'NEW_ASSIGNMENT') {
                      _showNewRequestNotification();
                    } else if (updateReason == 'RIDE_CANCELLED') {
                      // Show cancellation message instead
                      _showRideCancelledNotification();
                    }
                  }
                });
              } else {
                debugPrint('🔥 Update not relevant to current driver - ignoring');
              }
            },
          );

      // 2. Listen to notifications table for FCM tracking
      _notificationsChannel = Supabase.instance.client
          .channel('notifications_${user.id}')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'notifications',
            callback: (payload) {
              final notification = payload.newRecord;
              
              // Reset real-time timeout on any event
              _resetRealtimeTimeout();
              
              debugPrint('📱 NEW NOTIFICATION: ${notification['title']}');
              debugPrint('📱 Type: ${notification['type']}');
              debugPrint('📱 User ID: ${notification['user_id']}');
              
              // Only process notifications for current user
              if (notification['user_id'] == user.id && 
                  notification['type'] == 'ride_request' && 
                  mounted) {
                debugPrint('📱 Ride request notification received - refreshing UI');
                Future.delayed(const Duration(milliseconds: 200), () {
                  if (mounted) {
                    _loadRideRequests();
                    _loadActiveRide();
                  }
                });
              }
            },
          );

      // 3. Listen to messages table for message count updates
      _messagesChannel = Supabase.instance.client
          .channel('messages_${user.id}')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'messages',
            callback: (payload) {
              final message = payload.newRecord;
              
              // Reset real-time timeout on any event
              _resetRealtimeTimeout();
              
              debugPrint('💬 NEW MESSAGE: ${message['message_text']}');
              debugPrint('💬 Ride ID: ${message['ride_id']}');
              debugPrint('💬 Receiver ID: ${message['receiver_id']}');
              
              // Only update if message is for current driver
              if (message['receiver_id'] == user.id && mounted) {
                debugPrint('💬 New message received for driver - updating message count');
                // Play new message sound
                SoundService().playNewMessageSound();
                Future.delayed(const Duration(milliseconds: 200), () {
                  if (mounted) {
                    _loadActiveRide();
                  }
                });
              }
            },
          );

      // Subscribe all channels
      _rideRequestsChannel?.subscribe((status, err) {
        debugPrint('🔥 Ride requests channel status: $status');
        if (err != null) debugPrint('🔥 Ride requests channel error: $err');
        _handleChannelStatus(status, 'ride_requests');
      });

      _notificationsChannel?.subscribe((status, err) {
        debugPrint('📱 Notifications channel status: $status');
        if (err != null) debugPrint('📱 Notifications channel error: $err');
        _handleChannelStatus(status, 'notifications');
      });

      _messagesChannel?.subscribe((status, err) {
        debugPrint('💬 Messages channel status: $status');
        if (err != null) debugPrint('💬 Messages channel error: $err');
        _handleChannelStatus(status, 'messages');
      });
    });
    
    debugPrint('🔥 Enhanced realtime system setup complete!');
  }

  // Handle channel subscription status
  void _handleChannelStatus(RealtimeSubscribeStatus status, String channelName) {
    switch (status) {
      case RealtimeSubscribeStatus.subscribed:
        debugPrint('✅ $channelName channel subscribed successfully!');
        break;
      case RealtimeSubscribeStatus.channelError:
        debugPrint('❌ $channelName channel error - retrying in 10 seconds...');
        Future.delayed(const Duration(seconds: 10), () {
          if (mounted) {
            _setupRealtimeSubscription();
          }
        });
        break;
      case RealtimeSubscribeStatus.timedOut:
        debugPrint('⏰ $channelName channel timeout - retrying in 15 seconds...');
        Future.delayed(const Duration(seconds: 15), () {
          if (mounted) {
            _setupRealtimeSubscription();
          }
        });
        break;
      default:
        debugPrint('🔄 $channelName channel status: $status');
    }
  }

  // Edge function handles timeout processing automatically

  // Setup ride accepted callback for active ride refresh
  void _setupRideAcceptedCallback() {
    debugPrint('🎯 Setting up ride accepted callback...');
    
    RideRequestService.setOnRideAccepted(() {
      debugPrint('🎯 Ride accepted callback triggered - refreshing active ride');
      if (mounted) {
        // Small delay to ensure database update completes
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted) {
            _loadActiveRide();
            _loadRideRequests();
            
            // Show success message
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('ride_accepted_successfully'.tr()),
                backgroundColor: Colors.green,
                duration: const Duration(seconds: 2),
              ),
            );
          }
        });
      }
    });
    
    debugPrint('🎯 Ride accepted callback setup complete!');
  }





  void _showNewRequestNotification() {
    // Play sound effect for new request
    SoundService().playNewRequestSound();
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                Icons.notifications_active,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'new_ride_request_available'.tr(),
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF99CFCF),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      );
    }
  }

  void _showRideCancelledNotification() {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                Icons.cancel_outlined,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ride_was_cancelled'.tr(),
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: Colors.orange[600],
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      );
    }
  }

  Future<void> _loadRideRequests() async {
    setState(() {
      isLoadingRequests = true;
    });

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;

      debugPrint('=== Loading Ride Requests (Edge Function System) ===');
      debugPrint('Current user ID: ${user.id}');
      debugPrint('Current user email: ${user.email}');

      // Edge function handles unassigned ride processing automatically

      // Get ride requests assigned to current driver
      debugPrint('Getting assigned ride requests...');
      final assignedRequests = await RideRequestService().getAssignedRideRequests();
      
      debugPrint('Found ${assignedRequests.length} ride requests assigned to current driver');
      
      // Debug: Show details of each assigned request
      for (int i = 0; i < assignedRequests.length; i++) {
        final request = assignedRequests[i];
        debugPrint('Request $i: ID=${request['id']}, Status=${request['status']}, AssignedDriver=${request['assigned_driver_id']}, ExpiresAt=${request['assignment_expires_at']}');
        
        // Check if expired
        final assignmentExpiresAt = request['assignment_expires_at']?.toString();
        if (assignmentExpiresAt != null) {
          final expiresAt = DateTime.tryParse(assignmentExpiresAt);
          if (expiresAt != null) {
            final isExpired = DateTime.now().isAfter(expiresAt);
            debugPrint('  -> Expires at: $expiresAt, Is expired: $isExpired, Now: ${DateTime.now()}');
          }
        }
      }

      // Add distance information to requests
      final profileResponse = await Supabase.instance.client
          .from('profiles')
          .select('current_lat, current_lng')
          .eq('id', user.id)
          .single();

      final driverLat = profileResponse['current_lat'] as double?;
      final driverLng = profileResponse['current_lng'] as double?;

      // Filter out expired, rejected, or completed requests
      final validRequests = <Map<String, dynamic>>[];
      
      for (final request in assignedRequests) {
        final requestId = request['id']?.toString() ?? '';
        final status = request['status']?.toString() ?? 'unknown';
        final assignmentExpiresAt = request['assignment_expires_at']?.toString();
        
        // Skip if this request was already processed (rejected/accepted)
        if (_processedRequestIds.contains(requestId)) {
          debugPrint('Skipping processed request ${request['id']}');
          continue;
        }
        
        // Skip if status is not pending
        if (status != 'pending') {
          debugPrint('Skipping request ${request['id']} with status: $status');
          continue;
        }
        
        // Skip if assignment has expired
        if (assignmentExpiresAt != null) {
          final expiresAt = DateTime.tryParse(assignmentExpiresAt);
          if (expiresAt != null && DateTime.now().isAfter(expiresAt)) {
            debugPrint('Skipping expired request ${request['id']}');
            continue;
          }
        }
        
        validRequests.add(request);
        debugPrint('Valid request: ID=${request['id']}, Status=$status, ExpiresAt=$assignmentExpiresAt');
      }

      debugPrint('Valid requests after filtering: ${validRequests.length}');

      final processedRequests = <Map<String, dynamic>>[];
      
      for (final request in validRequests) {
        final pickupLat = (request['pickup_lat'] as num?)?.toDouble();
        final pickupLng = (request['pickup_lng'] as num?)?.toDouble();
        
        double distance = 0.0;
        if (driverLat != null && driverLng != null && pickupLat != null && pickupLng != null) {
          distance = _calculateDistance(driverLat, driverLng, pickupLat, pickupLng);
        }

        processedRequests.add({
          ...request,
          'distance_km': distance,
          'distance_text': distance > 0 ? '${distance.toStringAsFixed(1)} ${'km_away'.tr()}' : 'distance_not_available'.tr(),
        });
      }

      debugPrint('Final processed requests: ${processedRequests.length}');
      setState(() {
        rideRequests = processedRequests;
      });
      
      // Edge function handles countdown timers automatically
    } catch (e) {
      debugPrint('Error loading ride requests: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('failed_to_load_ride_requests'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      setState(() {
        isLoadingRequests = false;
      });
    }
  }

  double _calculateDistance(double lat1, double lng1, double lat2, double lng2) {
    const double earthRadius = 6371; // Earth's radius in kilometers
    
    final double dLat = _degreesToRadians(lat2 - lat1);
    final double dLng = _degreesToRadians(lng2 - lng1);
    
    final double a = 
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degreesToRadians(lat1)) * math.cos(_degreesToRadians(lat2)) * 
        math.sin(dLng / 2) * math.sin(dLng / 2);
    
    final double c = 2 * math.asin(math.sqrt(a));
    
    return earthRadius * c;
  }

  double _degreesToRadians(double degrees) {
    return degrees * (math.pi / 180);
  }

  String _getDisplayPaymentMethod(String? paymentMethod) {
    if (paymentMethod == null) return 'unknown'.tr();
    
    if (paymentMethod.toLowerCase() == 'cash') {
      return 'cash'.tr();
    } else if (paymentMethod.toLowerCase() == 'online payment' || 
               paymentMethod.toLowerCase().startsWith('stripe_pi_')) {
      return 'online_payment'.tr();
    } else {
      return paymentMethod;
    }
  }

  Future<void> _acceptRequest(int index) async {
    final request = rideRequests[index];
    final requestId = request['id'] as String;
    
    try {
      debugPrint('=== Accepting Ride Request (Queue System) ===');
      debugPrint('Ride Request ID: $requestId');

      // Mark as processed immediately to prevent it from reappearing
      setState(() {
        _processedRequestIds.add(requestId);
        rideRequests.removeAt(index);
      });

      // Use queue service to accept the ride
      final success = await RideRequestService().acceptRideRequest(requestId);
      
      if (success) {
        debugPrint('Ride request accepted successfully');

        // Reload active ride after accepting
        await _loadActiveRide();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'ride_request_accepted'.tr(),
                style: GoogleFonts.poppins(),
              ),
              backgroundColor: const Color(0xFF99CFCF),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      } else {
        debugPrint('Failed to accept ride request');
        // Remove from processed list if acceptance failed
        setState(() {
          _processedRequestIds.remove(requestId);
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('failed_to_accept_ride_request_expired'.tr()),
              backgroundColor: Colors.orange,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error accepting ride request: $e');
      // Remove from processed list if error occurred
      setState(() {
        _processedRequestIds.remove(requestId);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('failed_to_accept_ride_request'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _rejectRequest(int index) async {
    final request = rideRequests[index];
    final requestId = request['id'] as String;
    
    try {
      debugPrint('=== Rejecting Ride Request (Queue System) ===');
      debugPrint('Ride Request ID: $requestId');

      // Mark as processed immediately to prevent it from reappearing
      setState(() {
        _processedRequestIds.add(requestId);
        rideRequests.removeAt(index);
      });

      // Use queue service to reject the ride (this will reassign to next driver)
      final success = await RideRequestService().rejectRideRequest(requestId);
      
      if (success) {
        debugPrint('Ride request rejected and reassigned to next driver');

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'ride_request_rejected_and_reassigned'.tr(),
                style: GoogleFonts.poppins(),
              ),
              backgroundColor: Colors.orange,
              duration: const Duration(seconds: 2),
            ),
          );
        }

        // Realtime subscription will handle the update automatically
        // No need to manually refresh here
      } else {
        debugPrint('⚠️ Edge function returned false, but ride was removed from UI');
        debugPrint('⚠️ This may be normal if the rejection was processed successfully');
        // Don't remove from processed list - keep it removed from UI
        // Don't show error to user if the ride was already removed
        // The real-time subscription will handle any updates
      }
    } catch (e) {
      debugPrint('⚠️ Error in reject flow: $e');
      debugPrint('⚠️ Ride was removed from UI, so rejection may have succeeded');
      // Don't remove from processed list - keep it removed from UI
      // Don't show error to user if the ride was already removed
      // The real-time subscription will handle any updates
    }
  }

  Future<void> _startRide() async {
    if (activeRides.isEmpty || currentActiveRideIndex >= activeRides.length) return;
    
    final currentRide = activeRides[currentActiveRideIndex];

    // Check if ride is in 'accepted' status
    if (currentRide['status'] != 'accepted') {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('ride_must_be_accepted_before_starting'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    // Show verification code dialog
    final verificationCode = await _showVerificationCodeDialog();
    
    if (verificationCode == null || verificationCode.isEmpty) {
      // User cancelled or closed the dialog
      return;
    }

    try {
      // Get the ride's verification code from database
      final rideResponse = await Supabase.instance.client
          .from('ride_requests')
          .select('verification_code')
          .eq('id', currentRide['id'])
          .single();

      final storedCode = rideResponse['verification_code'] as String?;

      // Validate verification code
      if (storedCode == null || storedCode.trim().isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('verification_code_not_found'.tr()),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      if (verificationCode.trim() != storedCode.trim()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('invalid_verification_code'.tr()),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      // Verification code is correct, start the ride
      await Supabase.instance.client
          .from('ride_requests')
          .update({
            'status': 'in_progress',
            'started_at': DateTime.now().toIso8601String(),
          })
          .eq('id', currentRide['id']);

      await _loadActiveRide();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('ride_started'.tr()),
            backgroundColor: const Color(0xFF99CFCF),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error starting ride: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('failed_to_start_ride'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<String?> _showVerificationCodeDialog() async {
    final TextEditingController codeController = TextEditingController();

    return showDialog<String?>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'enter_verification_code'.tr(),
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'verification_code_description'.tr(),
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: Colors.grey[700],
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: codeController,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: InputDecoration(
                  labelText: 'verification_code'.tr(),
                  hintText: 'enter_6_digit_code'.tr(),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(
                      color: Color(0xFF99CFCF),
                      width: 2,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                style: GoogleFonts.poppins(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 2.0,
                ),
                textAlign: TextAlign.center,
                maxLength: 6,
                autofocus: true,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: Text(
                'cancel'.tr(),
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: Colors.grey[600],
                ),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                final code = codeController.text.trim();
                if (code.length == 6) {
                  Navigator.of(context).pop(code);
                } else if (code.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('please_enter_verification_code'.tr()),
                      backgroundColor: Colors.red,
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('verification_code_must_be_6_digits'.tr()),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF99CFCF),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
              ),
              child: Text(
                'start_ride'.tr(),
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Get commission rate from commission_settings table
  Future<double> _getCommissionRate(String paymentType) async {
    try {
      final response = await Supabase.instance.client
          .from('commission_settings')
          .select('commission_rate')
          .eq('payment_type', paymentType.toLowerCase())
          .eq('is_active', true)
          .maybeSingle();
      
      if (response != null && response['commission_rate'] != null) {
        final rate = (response['commission_rate'] as num).toDouble();
        debugPrint('📊 Commission rate for $paymentType: ${(rate * 100).toStringAsFixed(2)}%');
        return rate;
      } else {
        debugPrint('⚠️ No commission rate found for $paymentType, using default 0.0');
        return 0.0;
      }
    } catch (e) {
      debugPrint('❌ Error fetching commission rate for $paymentType: $e');
      return 0.0;
    }
  }

  Future<void> _completeRide() async {
    if (activeRides.isEmpty || currentActiveRideIndex >= activeRides.length) return;
    
    final currentRide = activeRides[currentActiveRideIndex];

    try {
      final rideId = currentRide['id'] as String;
      final estimatedFare = (currentRide['estimated_fare'] as num?)?.toDouble() ?? 0.0;
      final paymentMethod = currentRide['payment_method'] as String? ?? 'Online Payment';
      
      // Check if this is a Stripe payment that needs capture
      final isStripePayment = paymentMethod.toLowerCase().startsWith('stripe_pi_') || 
                              paymentMethod.toLowerCase().startsWith('pi_') ||
                              paymentMethod.toLowerCase() == 'online payment';
      
      debugPrint('Payment method: $paymentMethod');
      debugPrint('Is Stripe payment: $isStripePayment');
      debugPrint('Estimated fare: $estimatedFare');
      
      // Update ride status to completed
      await Supabase.instance.client
          .from('ride_requests')
          .update({
            'status': 'completed',
            'completed_at': DateTime.now().toIso8601String(),
          })
          .eq('id', rideId);

      // Complete discount usage if applicable
      try {
        debugPrint('🎫 Checking for discount usage completion...');
        final discountResponse = await Supabase.instance.client.functions.invoke(
          'complete-discount',
          body: {
            'ride_id': rideId,
          },
        );
        
        if (discountResponse.data != null && discountResponse.data['success'] == true) {
          debugPrint('✅ Discount usage completed successfully');
        } else {
          debugPrint('ℹ️ No discount usage found or already completed');
        }
      } catch (discountError) {
        debugPrint('❌ Error completing discount usage: $discountError');
        // Don't fail the ride completion if discount completion fails
      }

      // Capture Stripe payment if it's a Stripe payment intent
      if (isStripePayment) {
        debugPrint('Attempting to capture Stripe payment...');
        debugPrint('Payment Intent ID: $paymentMethod');
        debugPrint('Amount to capture (cents): ${(estimatedFare * 100).round()}');
        
        // Get payment intent ID from stripe_payments table if it's "Online Payment"
        String paymentIntentId = paymentMethod;
        
        if (paymentMethod.toLowerCase() == 'online payment') {
          debugPrint('Looking for Stripe payment for ride ID: $rideId');
          debugPrint('Ride ID type: ${rideId.runtimeType}');
          debugPrint('Ride ID length: ${rideId.length}');
          
          try {
            // Use service role to bypass RLS for stripe_payments table
            final stripePaymentResponse = await Supabase.instance.client
                .from('stripe_payments')
                .select('payment_intent_id, status')
                .eq('ride_id', rideId)
                .single();
            
            paymentIntentId = stripePaymentResponse['payment_intent_id'] as String;
            final paymentStatus = stripePaymentResponse['status'] as String;
            
            debugPrint('Found Stripe payment: $paymentIntentId, Status: $paymentStatus');
            
            // Check if payment is already captured
            if (paymentStatus == 'captured') {
              debugPrint('Payment already captured, skipping...');
              return;
            }
          } catch (e) {
            debugPrint('Error fetching Stripe payment: $e');
            debugPrint('Error type: ${e.runtimeType}');
            debugPrint('No Stripe payment record found for ride: $rideId');
            
            // If no Stripe payment record found, skip capture
            debugPrint('Skipping Stripe capture - no payment record found');
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('No payment information found - ride completed without payment capture'),
                  backgroundColor: Colors.orange,
                ),
              );
            }
            // Continue with normal ride completion without capture
            // Don't return here, let the ride complete normally
          }
        } else if (paymentMethod.toLowerCase().startsWith('pi_')) {
          paymentIntentId = 'stripe_$paymentMethod';
        }
        
        debugPrint('Final Payment Intent ID: $paymentIntentId');
        
        // Only attempt capture if we have a valid payment intent ID
        if (paymentIntentId != 'Online Payment' && paymentIntentId.isNotEmpty) {
          try {
            final captureResponse = await Supabase.instance.client.functions.invoke(
              'capture-stripe-payment',
              body: {
                'paymentIntentId': paymentIntentId,
                'amountToCapture': (estimatedFare * 100).round(), // Convert to cents
              },
            );
          
          debugPrint('Edge function response: ${captureResponse.data}');
          
          if (captureResponse.data == null || captureResponse.data['success'] != true) {
            debugPrint('Stripe capture failed: ${captureResponse.data}');
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Payment capture failed: ${captureResponse.data?['error'] ?? 'Unknown error'}'),
                  backgroundColor: Colors.red,
                ),
              );
            }
            return;
          }
          
            debugPrint('Stripe payment captured successfully: ${captureResponse.data}');
          } catch (e) {
            debugPrint('Error capturing Stripe payment: $e');
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Failed to capture payment: $e'),
                  backgroundColor: Colors.red,
                ),
              );
            }
            return;
          }
        } else {
          debugPrint('No valid payment intent ID found, skipping capture');
        }
      } else {
        debugPrint('Not a Stripe payment, skipping capture');
      }

      // Calculate earnings based on payment method
      double driverEarnings = 0.0;
      double commissionAmount = 0.0;
      
      // Check if payment method is cash or online payment (including Stripe payment intents)
      final isCashPayment = paymentMethod.toLowerCase() == 'cash';
      final isOnlinePayment = paymentMethod.toLowerCase() == 'online payment' || 
                             paymentMethod.toLowerCase().startsWith('stripe_pi_');
      
      if (isCashPayment) {
        // For cash payments: Only commission is deducted, no earnings added
        final commissionRate = await _getCommissionRate('cash');
        driverEarnings = 0.0; // No money added to wallet
        commissionAmount = estimatedFare * commissionRate; // Commission deducted from database
      } else if (isOnlinePayment) {
        // For online payments: commission deducted, remainder to driver
        final commissionRate = await _getCommissionRate('online');
        commissionAmount = estimatedFare * commissionRate; // Commission from database
        driverEarnings = estimatedFare - commissionAmount; // Remainder to driver
      } else {
        // For other payment methods: 100% to driver (no commission)
        driverEarnings = estimatedFare;
        commissionAmount = 0.0;
      }

      // Add driver earnings transaction
      if (driverEarnings > 0) {
        final user = Supabase.instance.client.auth.currentUser;
        if (user != null) {
          await Supabase.instance.client
              .from('wallet_transactions')
              .insert({
                'user_id': user.id,
                'ride_id': rideId,
                'amount': driverEarnings,
                'transaction_type': 'ride_earning',
                'description': 'Ride completed - ${paymentMethod.toLowerCase()} payment',
              });
        }
      }

      // Add commission transaction if cash payment
      if (commissionAmount > 0) {
        final user = Supabase.instance.client.auth.currentUser;
        if (user != null) {
          await Supabase.instance.client
              .from('wallet_transactions')
              .insert({
                'user_id': user.id,
                'ride_id': rideId,
                'amount': -commissionAmount, // Negative amount for commission
                'transaction_type': 'commission',
                'description': 'Commission fee - ${paymentMethod.toLowerCase()} payment (${(commissionAmount / estimatedFare * 100).toStringAsFixed(1)}%)',
              });
        }
      }

      // Send completion email to rider
      try {
        debugPrint('📧 Sending ride completion email...');
        final emailResponse = await Supabase.instance.client.functions.invoke(
          'send-ride-completion-email',
          body: {
            'rideId': rideId,
          },
        );
        
        if (emailResponse.data != null && emailResponse.data['success'] == true) {
          debugPrint('✅ Ride completion email sent successfully to ${emailResponse.data['recipient']}');
        } else {
          debugPrint('ℹ️ Email sending response: ${emailResponse.data}');
        }
      } catch (emailError) {
        debugPrint('❌ Error sending ride completion email: $emailError');
        // Don't fail the ride completion if email sending fails
      }

      setState(() {
        activeRides = [];
        currentActiveRideIndex = 0;
      });

      if (mounted) {
        String message;
        if (isCashPayment) {
          message = 'ride_completed_cash'.tr().replaceAll('{commission}', commissionAmount.toStringAsFixed(2));
        } else if (isOnlinePayment) {
          message = 'ride_completed_online'.tr()
              .replaceAll('{earnings}', driverEarnings.toStringAsFixed(2))
              .replaceAll('{commission}', commissionAmount.toStringAsFixed(2));
        } else {
          message = 'ride_completed_other'.tr().replaceAll('{earnings}', driverEarnings.toStringAsFixed(2));
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: const Color(0xFF99CFCF),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error completing ride: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('failed_to_complete_ride'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _openGoogleMapsNavigation() async {
    if (activeRides.isEmpty || currentActiveRideIndex >= activeRides.length) return;
    
    final currentRide = activeRides[currentActiveRideIndex];
    final destination = currentRide['destination_address'] as String?;
    if (destination == null || destination.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('destination_address_not_available'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    try {
      final encodedDestination = Uri.encodeComponent(destination);
      
      // Try different URL schemes in order of preference
      final List<String> urlSchemes = [
        'google.navigation:q=$encodedDestination&mode=d', // Google Maps app
        'https://www.google.com/maps/dir/?api=1&destination=$encodedDestination&travelmode=driving', // Web version
        'https://maps.google.com/maps?daddr=$encodedDestination', // Alternative web format
        'geo:0,0?q=$encodedDestination', // Geo scheme
      ];
      
      for (final urlScheme in urlSchemes) {
        try {
          final uri = Uri.parse(urlScheme);
          if (await canLaunchUrl(uri)) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
            return;
          }
        } catch (e) {
          debugPrint('Failed to launch $urlScheme: $e');
          continue;
        }
      }
      
      // If all schemes fail, show error message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('could_not_open_google_maps'.tr()),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
      
    } catch (e) {
      debugPrint('Error opening Google Maps: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('failed_to_open_navigation'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _openGoogleMapsToPickup() async {
    if (activeRides.isEmpty || currentActiveRideIndex >= activeRides.length) return;
    
    final currentRide = activeRides[currentActiveRideIndex];
    final pickup = currentRide['pickup_address'] as String?;
    if (pickup == null || pickup.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('pickup_address_not_available'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    try {
      final encodedPickup = Uri.encodeComponent(pickup);
      
      // Try different URL schemes in order of preference
      final List<String> urlSchemes = [
        'google.navigation:q=$encodedPickup&mode=d', // Google Maps app
        'https://www.google.com/maps/dir/?api=1&destination=$encodedPickup&travelmode=driving', // Web version
        'https://maps.google.com/maps?daddr=$encodedPickup', // Alternative web format
        'geo:0,0?q=$encodedPickup', // Geo scheme
      ];
      
      for (final urlScheme in urlSchemes) {
        try {
          final uri = Uri.parse(urlScheme);
          if (await canLaunchUrl(uri)) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
            return;
          }
        } catch (e) {
          debugPrint('Failed to launch $urlScheme: $e');
          continue;
        }
      }
      
      // If all schemes fail, show error message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('could_not_open_google_maps'.tr()),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
      
    } catch (e) {
      debugPrint('Error opening Google Maps to pickup: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('failed_to_open_pickup_navigation'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showRideDetails(Map<String, dynamic> ride) {
    final status = ride['status'] as String;
    final statusText = status == 'accepted' 
        ? 'waiting'.tr() 
        : status == 'in_progress' 
            ? 'active'.tr() 
            : status;
    
    final paymentMethod = ride['payment_method'] as String?;
    final paymentText = _getDisplayPaymentMethod(paymentMethod);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'ride_details'.tr(),
          style: GoogleFonts.poppins(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDetailRow(
                'rider_name'.tr(),
                ride['rider_name'] ?? 'unknown'.tr(),
                Icons.person,
              ),
              const SizedBox(height: 12),
              _buildDetailRow(
                'ride_status'.tr(),
                statusText,
                Icons.info,
              ),
              const SizedBox(height: 12),
              _buildDetailRow(
                'payment_method'.tr(),
                paymentText,
                Icons.payment,
              ),
              const SizedBox(height: 12),
              _buildDetailRow(
                'estimated_fare'.tr(),
                '€${ride['estimated_fare']?.toStringAsFixed(2) ?? '0.00'}',
                Icons.euro,
              ),
              const SizedBox(height: 12),
              if (ride['distance'] != null)
                _buildDetailRow(
                  'distance'.tr(),
                  '${ride['distance']?.toStringAsFixed(2) ?? '0.00'} km',
                  Icons.straighten,
                ),
              const SizedBox(height: 12),
              _buildDetailRow(
                'pickup'.tr(),
                ride['pickup_address'] ?? 'unknown_pickup'.tr(),
                Icons.location_on,
                isAddress: true,
              ),
              const SizedBox(height: 12),
              _buildDetailRow(
                'address'.tr(),
                ride['destination_address'] ?? 'unknown_destination'.tr(),
                Icons.flag,
                isAddress: true,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              'close'.tr(),
              style: GoogleFonts.poppins(
                color: const Color(0xFF99CFCF),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, IconData icon, {bool isAddress = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: const Color(0xFF99CFCF)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: Colors.black87,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: isAddress ? 3 : 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActiveRidesSection() {
    if (activeRides.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      children: [
        SizedBox(
          height: 280, // Fixed height for PageView
          child: PageView.builder(
            controller: _activeRidePageController,
            itemCount: activeRides.length,
            onPageChanged: (index) {
              setState(() {
                currentActiveRideIndex = index;
              });
            },
            itemBuilder: (context, index) {
              return _buildActiveRideCard(activeRides[index]);
            },
          ),
        ),
        // Dot indicators
        if (activeRides.length > 1)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                activeRides.length,
                (index) => Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: currentActiveRideIndex == index
                        ? const Color(0xFF99CFCF)
                        : Colors.grey[300],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildActiveRideCard(Map<String, dynamic> ride) {
    final status = ride['status'] as String;
    final isAccepted = status == 'accepted';
    final isInProgress = status == 'in_progress';
    
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: isAccepted ? Colors.orange[50] : Colors.green[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isAccepted ? Colors.orange[300]! : Colors.green[300]!,
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          isAccepted ? Icons.access_time : Icons.directions_car,
                          color: isAccepted ? Colors.orange[600] : Colors.green[600],
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isAccepted ? 'ride_accepted'.tr() : 'ride_in_progress'.tr(),
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isAccepted ? Colors.orange[700] : Colors.green[700],
                          ),
                        ),
                      ],
                    ),
                    if (ride['rider_name'] != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 28),
                        child: Text(
                          '${'with'.tr()} ${ride['rider_name']}',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: Colors.grey[600],
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isAccepted ? Colors.orange[100] : Colors.green[100],
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isAccepted ? 'waiting'.tr() : 'active'.tr(),
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isAccepted ? Colors.orange[700] : Colors.green[700],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  Icons.location_on,
                  size: 16,
                  color: Colors.green[600],
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ride['pickup_address'] ?? 'unknown_pickup'.tr(),
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      color: Colors.black87,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // Pickup navigation button
                GestureDetector(
                  onTap: () => _openGoogleMapsToPickup(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.green[600],
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.green[600]!.withValues(alpha: 0.3),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.navigation,
                          size: 14,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'pickup'.tr(),
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.flag,
                  size: 16,
                  color: Colors.red[600],
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ride['destination_address'] ?? 'unknown_destination'.tr(),
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      color: Colors.black87,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (isInProgress)
                  GestureDetector(
                    onTap: _openGoogleMapsNavigation,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF99CFCF),
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF99CFCF).withValues(alpha: 0.3),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.navigation,
                            size: 14,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'address'.tr(),
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '€${ride['estimated_fare']?.toStringAsFixed(2) ?? '0.00'}',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF99CFCF),
                  ),
                ),
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Details button
                      GestureDetector(
                        onTap: () => _showRideDetails(ride),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.grey[100],
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.grey[300]!),
                          ),
                          child: Icon(
                            Icons.info_outline,
                            color: Colors.grey[700],
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Message button with badge
                      GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => ChatPage(
                                rideId: ride['id'],
                                riderName: ride['rider_name'] ?? 'Rider',
                                driverName: 'Driver', // You can get this from user data
                              ),
                            ),
                          ).then((_) {
                            // Reload active rides to update message count after returning from chat
                            _loadActiveRide();
                          });
                        },
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.blue[50],
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.blue[300]!),
                              ),
                              child: Icon(
                                Icons.message,
                                color: Colors.blue[600],
                                size: 20,
                              ),
                            ),
                            if ((ride['message_count'] ?? 0) > 0)
                              Positioned(
                                right: -4,
                                top: -4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.red,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: Colors.white, width: 1.5),
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 18,
                                    minHeight: 18,
                                  ),
                                  child: Center(
                                    child: Text(
                                      (ride['message_count'] ?? 0).toString(),
                                      style: GoogleFonts.poppins(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (isAccepted)
                        Flexible(
                          child: ElevatedButton(
                            onPressed: _startRide,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.orange[600],
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: Text(
                              'start_ride'.tr(),
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                      else if (isInProgress)
                        Flexible(
                          child: ElevatedButton(
                            onPressed: _completeRide,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green[600],
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: Text(
                              'complete_ride'.tr(),
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentPage() {
    switch (selectedIndex) {
      case 0:
        return _buildHomePage();
      case 1:
        return const RidesPage();
      case 2:
        return const WalletPage();
      default:
        return _buildHomePage();
    }
  }

  Widget _buildHomePage() {
    return Column(
      children: [
        // Header
        Padding(
          padding: const EdgeInsets.all(20.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  // Profile Photo
                  GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const ProfilePage(),
                        ),
                      );
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF99CFCF),
                        border: Border.all(
                          color: const Color(0xFF99CFCF),
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.person,
                        size: 24,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Adrigo+',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  // Settings Button
                  GestureDetector(
                    onTap: () async {
                      final result = await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const DriverSettingsPage(),
                        ),
                      );
                      // If settings were changed, reload ride requests
                      if (result == true) {
                        _loadRideRequests();
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(
                        Icons.location_searching,
                        color: Colors.grey[600],
                        size: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'offline'.tr(),
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    value: isOnline,
                    onChanged: isLoading ? null : (value) {
                      _updateDriverStatus(value);
                    },
                    activeThumbColor: const Color(0xFF99CFCF),
                    activeTrackColor: const Color(0xFF99CFCF).withValues(alpha: 0.3),
                    inactiveThumbColor: Colors.grey,
                    inactiveTrackColor: Colors.grey[300],
                  ),
                  const SizedBox(width: 8),
                  if (isLoading)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF99CFCF)),
                      ),
                    )
                  else
                    Text(
                      isOnline ? 'online'.tr() : 'offline'.tr(),
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: isOnline ? const Color(0xFF99CFCF) : Colors.grey[600],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        
        // Active Rides with PageView
        if (activeRides.isNotEmpty) _buildActiveRidesSection(),
        
        // Ride Requests List
        Expanded(
          child: isLoadingRequests
              ? const Center(
                  child: CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF99CFCF)),
                  ),
                )
              : rideRequests.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.location_searching,
                            size: 64,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'no_ride_requests_available'.tr(),
                            style: GoogleFonts.poppins(
                              fontSize: 18,
                              color: Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'well_notify_when_new_requests_come_in'.tr(),
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              color: Colors.grey[500],
                            ),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadRideRequests,
                      color: const Color(0xFF99CFCF),
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: rideRequests.length,
                        itemBuilder: (context, index) {
              final request = rideRequests[index];
              return Container(
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey[50],
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'new_request'.tr(),
                                style: GoogleFonts.poppins(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87,
                                ),
                              ),
                              if (request['rider_name'] != null)
                                Text(
                                  '${'from'.tr()} ${request['rider_name']}',
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    color: Colors.grey[600],
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                            ],
                          ),
                          // Edge function handles timing automatically
                          Row(
                            children: [
                              // Reject button
                              GestureDetector(
                                onTap: () {
                                  _rejectRequest(index);
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.red[50],
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: Colors.red[300]!),
                                  ),
                                  child: Icon(
                                    Icons.close,
                                    color: Colors.red[600],
                                    size: 20,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Accept button
                              GestureDetector(
                                onTap: () {
                                  _acceptRequest(index);
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF99CFCF).withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: const Color(0xFF99CFCF)),
                                  ),
                                  child: Icon(
                                    Icons.check,
                                    color: const Color(0xFF99CFCF),
                                    size: 20,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                       Text(
                         request['distance_text'] ?? 'unknown_distance'.tr(),
                         style: GoogleFonts.poppins(
                           fontSize: 14,
                           color: Colors.grey[600],
                         ),
                       ),
                       const SizedBox(height: 12),
                       Container(
                         height: 1,
                         color: Colors.grey[300],
                       ),
                       const SizedBox(height: 12),
                       Row(
                         children: [
                           Icon(
                             Icons.location_on,
                             size: 16,
                             color: Colors.green[600],
                           ),
                           const SizedBox(width: 8),
                           Expanded(
                             child: Text(
                               request['pickup_address'] ?? 'unknown_pickup'.tr(),
                               style: GoogleFonts.poppins(
                                 fontSize: 14,
                                 color: Colors.black87,
                               ),
                             ),
                           ),
                         ],
                       ),
                       const SizedBox(height: 8),
                       Row(
                         children: [
                           Icon(
                             Icons.flag,
                             size: 16,
                             color: Colors.red[600],
                           ),
                           const SizedBox(width: 8),
                           Expanded(
                             child: Text(
                               request['destination_address'] ?? 'unknown_destination'.tr(),
                               style: GoogleFonts.poppins(
                                 fontSize: 14,
                                 color: Colors.black87,
                               ),
                             ),
                           ),
                         ],
                       ),
                       const SizedBox(height: 12),
                       Row(
                         mainAxisAlignment: MainAxisAlignment.spaceBetween,
                         children: [
                           Row(
                             children: [
                               Icon(
                                 request['payment_method']?.toString().toLowerCase() == 'cash'
                                     ? Icons.money 
                                     : Icons.payment,
                                 size: 16,
                                 color: request['payment_method']?.toString().toLowerCase() == 'cash'
                                     ? Colors.green[600] 
                                     : const Color(0xFF99CFCF),
                               ),
                               const SizedBox(width: 4),
                               Text(
                                 _getDisplayPaymentMethod(request['payment_method']),
                                 style: GoogleFonts.poppins(
                                   fontSize: 12,
                                   color: Colors.grey[600],
                                   fontWeight: FontWeight.w500,
                                 ),
                               ),
                             ],
                           ),
                           Container(
                             padding: const EdgeInsets.symmetric(
                               horizontal: 8,
                               vertical: 4,
                             ),
                             decoration: BoxDecoration(
                               color: const Color(0xFF99CFCF).withValues(alpha: 0.1),
                               borderRadius: BorderRadius.circular(12),
                               border: Border.all(
                                 color: const Color(0xFF99CFCF).withValues(alpha: 0.3),
                               ),
                             ),
                             child: Text(
                               '€${request['estimated_fare']?.toStringAsFixed(2) ?? '0.00'}',
                               style: GoogleFonts.poppins(
                                 fontSize: 14,
                                 fontWeight: FontWeight.bold,
                                 color: const Color(0xFF99CFCF),
                               ),
                             ),
                           ),
                         ],
                       ),
                    ],
                  ),
                ),
              );
                        },
                      ),
                    ),
        ),
      ],
    );
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: _buildCurrentPage(),
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 8,
              offset: Offset(0, -2),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: selectedIndex,
          onTap: (index) {
            setState(() {
              selectedIndex = index;
            });
          },
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          selectedItemColor: const Color(0xFF99CFCF),
          unselectedItemColor: Colors.black87,
          selectedLabelStyle: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
          unselectedLabelStyle: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
          items: [
            BottomNavigationBarItem(
              icon: Icon(
                selectedIndex == 0 ? Icons.home : Icons.home_outlined,
                size: 24,
              ),
              label: 'home'.tr(),
            ),
            BottomNavigationBarItem(
              icon: Icon(
                selectedIndex == 1 ? Icons.directions_car : Icons.directions_car_outlined,
                size: 24,
              ),
              label: 'rides'.tr(),
            ),
            BottomNavigationBarItem(
              icon: Icon(
                selectedIndex == 2 ? Icons.account_balance_wallet : Icons.account_balance_wallet_outlined,
                size: 24,
              ),
              label: 'wallet'.tr(),
            ),
          ],
        ),
      ),
    );
  }

  // Start edge function queue processing
  void _startQueueProcessing() {
    debugPrint('🔥 Starting edge function queue processing...');
    
    // Process queue immediately
    RideRequestService().processRideQueue();
    
    // Then process every 7 seconds (faster processing for better UX)
    _queueProcessingTimer = Timer.periodic(const Duration(seconds: 7), (timer) {
      debugPrint('🔥 Periodic queue processing...');
      RideRequestService().processRideQueue();
    });
  }

  // Start real-time timeout monitoring - SYNCED WITH ASSIGNMENT TIMEOUT (20s)
  void _startRealtimeTimeoutMonitoring() {
    debugPrint('⏰ Starting real-time timeout monitoring (20 seconds - synced with assignment timeout)...');
    
    // Cancel existing timer
    _realtimeTimeoutTimer?.cancel();
    
    // Set initial timeout
    _lastRealtimeEvent = DateTime.now();
    
    // Start monitoring timer - check every 3 seconds for 20s timeout
    _realtimeTimeoutTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      
      final now = DateTime.now();
      final timeSinceLastEvent = _lastRealtimeEvent?.difference(now).abs().inSeconds ?? 0;
      
      debugPrint('⏰ Real-time timeout check (every 3s): ${timeSinceLastEvent}s since last event');
      
      if (timeSinceLastEvent >= 20) {
        debugPrint('⚠️ Real-time timeout reached (20s) - refreshing page due to assignment timeout...');
        _refreshPageDueToAssignmentTimeout();
        timer.cancel();
      }
    });
  }

  // Reset real-time timeout
  void _resetRealtimeTimeout() {
    _lastRealtimeEvent = DateTime.now();
    debugPrint('⏰ Real-time timeout reset - last event: $_lastRealtimeEvent');
  }

  // Refresh page due to assignment timeout (20s)
  void _refreshPageDueToAssignmentTimeout() {
    if (!mounted) return;
    
    debugPrint('🔄 Refreshing page due to assignment timeout (20s)...');
    
    // Refresh all data (no SnackBar message)
    _loadRideRequests();
    _loadActiveRide();
    
    // Restart real-time monitoring
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        _startRealtimeTimeoutMonitoring();
      }
    });
  }


  // Edge function handles countdown automatically
}
