import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart';

class LocationService {
  static final LocationService _instance = LocationService._internal();
  factory LocationService() => _instance;
  LocationService._internal();

  Timer? _locationTimer;
  bool _isLocationTracking = false;
  double? _lastLatitude;
  double? _lastLongitude;
  DateTime? _lastUpdateTime;
  StreamSubscription<Position>? _positionStream;

  // Get current user
  String? get _userId => Supabase.instance.client.auth.currentUser?.id;

  // Start location tracking
  Future<bool> startLocationTracking() async {
    try {
      debugPrint('=== Starting Location Tracking ===');
      
      // Check permissions first
      debugPrint('Checking location permissions...');
      if (!await _checkLocationPermissions()) {
        debugPrint('Location permissions check failed');
        return false;
      }
      debugPrint('Location permissions check passed');

      // Check battery optimization on Android
      if (Platform.isAndroid) {
        debugPrint('Checking battery optimization...');
        final batteryOptimized = await _isBatteryOptimizationDisabled();
        debugPrint('Battery optimization status: $batteryOptimized');
        if (!batteryOptimized) {
          debugPrint('Battery optimization is enabled, but continuing with location tracking');
          // Don't return false, continue with location tracking
        }
      }

      // Start tracking
      debugPrint('Setting location tracking to true...');
      _isLocationTracking = true;
      debugPrint('Location tracking started successfully');
      
      debugPrint('Setting up distance-based location update system...');
      
      // Start GPS position stream for continuous location tracking
      debugPrint('Starting GPS position stream...');
      _startLocationStream();

      // Initial location update
      debugPrint('Performing initial location update...');
      await _updateLocation();
      
      debugPrint('=== Location Tracking Started Successfully ===');
      return true;
    } catch (e) {
      debugPrint('Error starting location tracking: $e');
      debugPrint('Error details: ${e.toString()}');
      return false;
    }
  }

  // Stop location tracking
  void stopLocationTracking() {
    _isLocationTracking = false;
    _locationTimer?.cancel();
    _locationTimer = null;
    _positionStream?.cancel();
    _positionStream = null;
  }

  // Check if location tracking is active
  bool get isTracking => _isLocationTracking;

  // Check location permissions
  Future<bool> _checkLocationPermissions() async {
    try {
      // Check location permission
      final locationStatus = await Permission.location.status;
      if (locationStatus != PermissionStatus.granted) {
        debugPrint('Location permission not granted: $locationStatus');
        return false;
      }

      // Check background location permission
      final backgroundLocationStatus = await Permission.locationAlways.status;
      if (backgroundLocationStatus != PermissionStatus.granted) {
        debugPrint('Background location permission not granted: $backgroundLocationStatus');
        return false;
      }

      debugPrint('All location permissions are granted');
      return true;
    } catch (e) {
      debugPrint('Error checking location permissions: $e');
      return false;
    }
  }

  // Check if battery optimization is disabled
  Future<bool> _isBatteryOptimizationDisabled() async {
    try {
      if (!Platform.isAndroid) return true;

      // Check if user has already confirmed battery optimization
      final prefs = await SharedPreferences.getInstance();
      final batteryOptimized = prefs.getBool('battery_optimization_disabled') ?? false;
      
      return batteryOptimized;
    } catch (e) {
      debugPrint('Error checking battery optimization: $e');
      return false;
    }
  }

  // Mark battery optimization as disabled
  Future<void> markBatteryOptimizationDisabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('battery_optimization_disabled', true);
    } catch (e) {
      debugPrint('Error saving battery optimization status: $e');
    }
  }

  // Update location with real GPS data
  Future<void> _updateLocation() async {
    try {
      if (!_isLocationTracking) {
        debugPrint('🚫 Location tracking is not active, skipping update');
        return;
      }

      debugPrint('🔄 Starting location update process...');

      // Check if location services are enabled
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('🚫 Location services are disabled');
        return;
      }

      debugPrint('✅ Location services are enabled, getting current position...');

      // Get current position
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );

      debugPrint('📍 GPS position obtained: ${position.latitude}, ${position.longitude} (accuracy: ${position.accuracy}m)');

      // Check if we should update based on distance and time
      final shouldUpdate = _shouldUpdateLocation(position.latitude, position.longitude);
      
      if (!shouldUpdate) {
        debugPrint('⏭️ Location update skipped - not enough distance moved or too recent');
        return;
      }

      debugPrint('✅ Location update approved, proceeding with database update...');

      // Update profiles table with current location
      debugPrint('📊 Updating profiles table with location...');
      await _updateProfilesLocation(position.latitude, position.longitude);
      
      // Send to Supabase edge function
      debugPrint('🌐 Sending location to Supabase edge function...');
      await _sendLocationToSupabase(position.latitude, position.longitude, position.accuracy);
      
      // Update last known location and time
      _lastLatitude = position.latitude;
      _lastLongitude = position.longitude;
      _lastUpdateTime = DateTime.now();
      
      debugPrint('✅ Location update completed successfully at ${DateTime.now().toIso8601String()}');
    } catch (e) {
      debugPrint('❌ Error updating location: $e');
      debugPrint('❌ Error details: ${e.toString()}');
    }
  }

  // Check if location should be updated based on distance only
  bool _shouldUpdateLocation(double latitude, double longitude) {
    // Always update if no previous location
    if (_lastLatitude == null || _lastLongitude == null || _lastUpdateTime == null) {
      debugPrint('🆕 First location update or no previous location');
      return true;
    }
    
    // Check distance-based update (50 meters minimum)
    final distance = _calculateDistance(_lastLatitude!, _lastLongitude!, latitude, longitude);
    if (distance >= 50.0) {
      debugPrint('📏 Distance-based update: ${distance.toStringAsFixed(1)}m moved');
      return true;
    }
    
    debugPrint('⏭️ Location update skipped: ${distance.toStringAsFixed(1)}m moved (need 50m minimum)');
    return false;
  }

  // Calculate distance between two coordinates in meters
  double _calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    const double earthRadius = 6371000; // Earth's radius in meters
    
    final double dLat = _degreesToRadians(lat2 - lat1);
    final double dLon = _degreesToRadians(lon2 - lon1);
    
    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degreesToRadians(lat1)) * math.cos(_degreesToRadians(lat2)) *
        math.sin(dLon / 2) * math.sin(dLon / 2);
    
    final double c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    
    return earthRadius * c;
  }

  // Convert degrees to radians
  double _degreesToRadians(double degrees) {
    return degrees * (math.pi / 180);
  }

  // Update profiles table with current location
  Future<void> _updateProfilesLocation(double latitude, double longitude) async {
    try {
      if (_userId == null) {
        debugPrint('❌ No user ID available for location update');
        return;
      }

      debugPrint('📊 Updating profiles table for user: $_userId with location: $latitude, $longitude');

      final response = await Supabase.instance.client
          .from('profiles')
          .update({
            'current_lat': latitude,
            'current_lng': longitude,
            'last_location_update': DateTime.now().toIso8601String(),
          })
          .eq('id', _userId!);

      debugPrint('📊 Profiles table update response: $response');
      debugPrint('✅ Profiles table updated successfully with location: $latitude, $longitude');
    } catch (e) {
      debugPrint('❌ Error updating profiles location: $e');
      debugPrint('❌ Error details: ${e.toString()}');
    }
  }

  // Send location to Supabase edge function
  Future<void> _sendLocationToSupabase(double latitude, double longitude, double accuracy) async {
    try {
      if (_userId == null) {
        debugPrint('❌ No user ID available for location update');
        return;
      }

      debugPrint('🌐 Sending location to edge function: $latitude, $longitude (accuracy: ${accuracy}m)');

      final response = await Supabase.instance.client.functions.invoke(
        'location-update',
        body: {
          'user_id': _userId,
          'latitude': latitude,
          'longitude': longitude,
          'accuracy': accuracy,
          'timestamp': DateTime.now().toIso8601String(),
        },
      );

      if (response.status != 200) {
        debugPrint('❌ Error sending location to Supabase: ${response.data}');
      } else {
        debugPrint('✅ Location sent to edge function successfully: $latitude, $longitude');
      }
    } catch (e) {
      debugPrint('❌ Error sending location to Supabase: $e');
      debugPrint('❌ Error details: ${e.toString()}');
    }
  }

  // Show permission dialog
  static Future<void> showPermissionDialog(BuildContext context) async {
    return showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Location Permission Required'),
          content: const Text(
            'This app needs location permission to track your position while driving. '
            'Please grant location permission to continue.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(context).pop();
                await Permission.location.request();
                await Permission.locationAlways.request();
                
                // If permissions are still denied, open app settings
                final locationStatus = await Permission.location.status;
                final backgroundStatus = await Permission.locationAlways.status;
                
                if (locationStatus != PermissionStatus.granted || 
                    backgroundStatus != PermissionStatus.granted) {
                  await openAppSettings();
                }
              },
              child: const Text('Grant Permission'),
            ),
          ],
        );
      },
    );
  }

  // Show battery optimization dialog
  static Future<void> showBatteryOptimizationDialog(BuildContext context) async {
    return showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Battery Optimization Required'),
          content: const Text(
            'To ensure location tracking works properly in the background, please disable battery optimization for this app.\n\n'
            'This will allow the app to continue tracking your location even when the screen is off.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(context).pop();
                // Open app settings for battery optimization
                await openAppSettings();
              },
              child: const Text('Open Settings'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.of(context).pop();
                // Mark as completed (user confirms they disabled battery optimization)
                final locationService = LocationService();
                await locationService.markBatteryOptimizationDisabled();
                
                // Try to start location tracking again
                await locationService.startLocationTracking();
              },
              child: const Text('I\'ve Disabled It'),
            ),
          ],
        );
      },
    );
  }

  // Start GPS position stream for continuous location tracking
  void _startLocationStream() {
    try {
      debugPrint('🔄 Starting GPS position stream...');
      
      _positionStream = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10, // Update every 10 meters
        ),
      ).listen(
        (Position position) {
          debugPrint('📍 GPS stream update: ${position.latitude}, ${position.longitude} (accuracy: ${position.accuracy}m)');
          
          // Check if we should update based on distance
          final shouldUpdate = _shouldUpdateLocation(position.latitude, position.longitude);
          
          if (shouldUpdate) {
            debugPrint('✅ GPS stream update approved, proceeding with database update...');
            _updateLocationFromStream(position.latitude, position.longitude, position.accuracy);
          } else {
            debugPrint('⏭️ GPS stream update skipped - not enough distance moved');
          }
        },
        onError: (error) {
          debugPrint('❌ GPS stream error: $error');
        },
      );
      
      debugPrint('✅ GPS position stream started successfully');
    } catch (e) {
      debugPrint('❌ Error starting GPS position stream: $e');
    }
  }

  // Update location from GPS stream
  Future<void> _updateLocationFromStream(double latitude, double longitude, double accuracy) async {
    try {
      if (!_isLocationTracking) {
        debugPrint('🚫 Location tracking is not active, skipping stream update');
        return;
      }

      debugPrint('🔄 Processing GPS stream location update...');

      // Update profiles table with current location
      debugPrint('📊 Updating profiles table with stream location...');
      await _updateProfilesLocation(latitude, longitude);
      
      // Send to Supabase edge function
      debugPrint('🌐 Sending stream location to Supabase edge function...');
      await _sendLocationToSupabase(latitude, longitude, accuracy);
      
      // Update last known location and time
      _lastLatitude = latitude;
      _lastLongitude = longitude;
      _lastUpdateTime = DateTime.now();
      
      debugPrint('✅ GPS stream location update completed successfully at ${DateTime.now().toIso8601String()}');
    } catch (e) {
      debugPrint('❌ Error updating location from stream: $e');
      debugPrint('❌ Error details: ${e.toString()}');
    }
  }
}
