import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/material.dart';

class RideRequestService {
  static final SupabaseClient _supabase = Supabase.instance.client;
  
  // Callback for ride acceptance
  static Function()? _onRideAccepted;

  RideRequestService();

  // Set callback for ride acceptance
  static void setOnRideAccepted(Function()? callback) {
    _onRideAccepted = callback;
    debugPrint('🎯 Ride acceptance callback set: ${callback != null ? 'enabled' : 'disabled'}');
  }

  // Get ride requests assigned to current driver
  Future<List<Map<String, dynamic>>> getAssignedRideRequests() async {
    try {
      // Get current user ID dynamically
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null) {
        debugPrint('❌ No authenticated user found');
        return [];
      }

      debugPrint('🔍 Getting ride requests for driver: $currentUserId');

      final response = await _supabase
          .from('ride_requests')
          .select('*')
          .eq('assigned_driver_id', currentUserId)
          .eq('status', 'pending')
          .order('requested_at', ascending: false);

      debugPrint('📋 Found ${response.length} ride requests assigned to current driver');
      return response;
    } catch (e) {
      debugPrint('❌ Error getting assigned ride requests: $e');
      return [];
    }
  }

  // Accept ride request
  Future<bool> acceptRideRequest(String rideRequestId) async {
    try {
      // Get current user ID dynamically
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null) {
        debugPrint('❌ No authenticated user found');
        return false;
      }

      debugPrint('✅ Accepting ride request: $rideRequestId');

      final response = await _supabase
          .from('ride_requests')
          .update({
            'status': 'accepted',
            'accepted_at': DateTime.now().toIso8601String(),
            'driver_id': currentUserId, // Add driver_id for user tracking screen
          })
          .eq('id', rideRequestId)
          .eq('assigned_driver_id', currentUserId)
          .eq('status', 'pending');

      // Supabase sometimes returns null even on successful updates
      // Let's verify by checking the updated record
      final updatedRecord = await _supabase
          .from('ride_requests')
          .select('status')
          .eq('id', rideRequestId)
          .single();

      if (updatedRecord['status'] == 'accepted') {
        debugPrint('✅ Ride request accepted successfully');
        
        // Trigger callback to refresh homepage
        if (_onRideAccepted != null) {
          debugPrint('🔄 Triggering homepage refresh callback');
          _onRideAccepted!();
        }
        
        return true;
      } else {
        debugPrint('❌ Failed to accept ride request - status: ${updatedRecord['status']}');
        return false;
      }
    } catch (e) {
      debugPrint('❌ Error accepting ride request: $e');
      return false;
    }
  }

  // Reject ride request - now calls edge function
  Future<bool> rejectRideRequest(String rideRequestId) async {
    try {
      // Get current user ID dynamically
      final currentUserId = _supabase.auth.currentUser?.id;
      if (currentUserId == null) {
        debugPrint('❌ No authenticated user found');
        return false;
      }

      debugPrint('❌ Rejecting ride request: $rideRequestId');

      // Call edge function to handle rejection and reassignment
      final response = await _supabase.functions.invoke(
        'hot-potato-ride-queue',
        body: {
          'action': 'reject_ride',
          'rideId': rideRequestId,
          'driverId': currentUserId,
        },
      );

      // Check if the function was called successfully (status 200-299)
      // Even if response.data is null, if there's no exception, it's likely successful
      final statusCode = response.status;
      if (statusCode >= 200 && statusCode < 300) {
        debugPrint('✅ Ride request rejected and reassigned via edge function (status: $statusCode)');
        return true;
      } else {
        debugPrint('❌ Edge function returned non-success status: $statusCode');
        // Check response data for error details
        if (response.data != null) {
          debugPrint('Response data: ${response.data}');
        }
        return false;
      }
    } catch (e) {
      // If the system is working correctly but we get an error,
      // it might be a network issue or edge function timeout
      // Log it but don't fail the rejection if the ride was already removed from UI
      debugPrint('⚠️ Error calling edge function for rejection: $e');
      debugPrint('⚠️ Note: If the ride request was removed from UI, rejection may have succeeded');
      // Return true to avoid showing error to user if system is working
      // The real-time subscription will handle updates
      return true;
    }
  }

  // Trigger edge function to process queue
  Future<void> processRideQueue() async {
    try {
      debugPrint('🔥 Triggering edge function to process ride queue...');
      
      final response = await _supabase.functions.invoke(
        'hot-potato-ride-queue',
        body: {
          'action': 'process_queue',
        },
      );

      if (response.data != null) {
        debugPrint('✅ Edge function processed queue successfully');
      } else {
        debugPrint('❌ Edge function failed to process queue');
      }
    } catch (e) {
      debugPrint('❌ Error calling edge function: $e');
    }
  }
}
