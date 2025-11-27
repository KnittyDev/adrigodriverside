import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';

class ImageUploadService {
  static final SupabaseClient _supabase = Supabase.instance.client;

  // Upload message image to Supabase Storage
  static Future<String?> uploadMessageImage({
    required File imageFile,
    required String rideId,
    required String userId,
  }) async {
    try {
      print('📤 Uploading message image for ride: $rideId');
      
      // Generate unique filename
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = '${userId}_${rideId}_${timestamp}.jpg';
      
      // Upload to Supabase Storage
      await _supabase.storage
          .from('message-images')
          .upload(fileName, imageFile);

      // Get public URL
      final imageUrl = _supabase.storage
          .from('message-images')
          .getPublicUrl(fileName);

      print('📤 Image uploaded successfully: $imageUrl');
      return imageUrl;
    } catch (e) {
      print('❌ Error uploading message image: $e');
      return null;
    }
  }

  // Upload profile image to Supabase Storage
  static Future<String?> uploadProfileImage({
    required File imageFile,
    required String userId,
  }) async {
    try {
      print('📤 Uploading profile image for user: $userId');
      
      // Generate unique filename
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = '${userId}_profile_${timestamp}.jpg';
      
      // Upload to Supabase Storage
      await _supabase.storage
          .from('profile-images')
          .upload(fileName, imageFile);

      // Get public URL
      final imageUrl = _supabase.storage
          .from('profile-images')
          .getPublicUrl(fileName);

      print('📤 Profile image uploaded successfully: $imageUrl');
      return imageUrl;
    } catch (e) {
      print('❌ Error uploading profile image: $e');
      return null;
    }
  }

  // Delete image from Supabase Storage
  static Future<bool> deleteImage(String imageUrl) async {
    try {
      print('🗑️ Deleting image: $imageUrl');
      
      // Extract filename from URL
      final uri = Uri.parse(imageUrl);
      final pathSegments = uri.pathSegments;
      final fileName = pathSegments.last;
      
      // Determine bucket based on URL
      String bucket;
      if (imageUrl.contains('message-images')) {
        bucket = 'message-images';
      } else if (imageUrl.contains('profile-images')) {
        bucket = 'profile-images';
      } else {
        print('❌ Unknown bucket for image: $imageUrl');
        return false;
      }
      
      // Delete from Supabase Storage
      await _supabase.storage
          .from(bucket)
          .remove([fileName]);

      print('🗑️ Image deleted successfully');
      return true;
    } catch (e) {
      print('❌ Error deleting image: $e');
      return false;
    }
  }
}
