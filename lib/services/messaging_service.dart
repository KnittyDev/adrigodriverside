import 'package:supabase_flutter/supabase_flutter.dart';
import 'image_upload_service.dart';
import 'dart:async';
import 'dart:io';

class Message {
  final String id;
  final String rideId;
  final String senderId;
  final String receiverId;
  final String? messageText;
  final String messageType;
  final String? imageUrl;
  final DateTime createdAt;
  final DateTime updatedAt;

  Message({
    required this.id,
    required this.rideId,
    required this.senderId,
    required this.receiverId,
    this.messageText,
    required this.messageType,
    this.imageUrl,
    required this.createdAt,
    required this.updatedAt,
  });

  factory Message.fromMap(Map<String, dynamic> map) {
    return Message(
      id: map['id'] as String,
      rideId: map['ride_id'] as String,
      senderId: map['sender_id'] as String,
      receiverId: map['receiver_id'] as String,
      messageText: map['message_text'] as String?,
      messageType: map['message_type'] as String,
      imageUrl: map['image_url'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'ride_id': rideId,
      'sender_id': senderId,
      'receiver_id': receiverId,
      'message_text': messageText,
      'message_type': messageType,
      'image_url': imageUrl,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }
}

class MessagingService {
  static final SupabaseClient _supabase = Supabase.instance.client;
  static final StreamController<List<Message>> _messagesController = 
      StreamController<List<Message>>.broadcast();
  
  static Stream<List<Message>> get messagesStream => _messagesController.stream;
  static List<Message> _currentMessages = [];
  static String? _currentRideId;
  static RealtimeChannel? _currentChannel;
  static bool _isSubscribed = false;

  // Get messages for a specific ride (without adding to stream)
  static Future<List<Message>> getMessages(String rideId, {bool updateStream = false}) async {
    try {
      print('📨 Fetching messages for ride: $rideId');
      final response = await _supabase
          .from('messages')
          .select('*')
          .eq('ride_id', rideId)
          .order('created_at', ascending: true);

      final messages = (response as List)
          .map((message) => Message.fromMap(message))
          .toList();

      // Sort messages by created_at to ensure proper order
      messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));

      print('📨 Fetched ${messages.length} messages from database');
      
      // Only update stream if explicitly requested and rideId matches
      if (updateStream && _currentRideId == rideId) {
        // Check if messages actually changed before updating stream
        final hasNewMessages = messages.length != _currentMessages.length ||
            messages.any((msg) => !_currentMessages.any((m) => m.id == msg.id));
        
        if (hasNewMessages) {
          _currentMessages = messages;
          _messagesController.add(List.from(_currentMessages));
          print('📨 Updated stream with ${messages.length} messages');
        } else {
          print('📨 No new messages, skipping stream update');
        }
      } else if (updateStream) {
        // If rideId changed, update everything
        _currentMessages = messages;
        _currentRideId = rideId;
        _messagesController.add(List.from(_currentMessages));
        print('📨 Updated stream with ${messages.length} messages (new ride)');
      } else {
        // Just update internal state without stream update
        _currentMessages = messages;
        _currentRideId = rideId;
      }

      return messages;
    } catch (e) {
      print('❌ Error fetching messages: $e');
      return [];
    }
  }

  // Send a text message
  static Future<bool> sendTextMessage({
    required String rideId,
    required String receiverId,
    required String messageText,
  }) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return false;

      final now = DateTime.now().toUtc();
      final messageData = {
        'ride_id': rideId,
        'sender_id': user.id,
        'receiver_id': receiverId,
        'message_text': messageText,
        'message_type': 'text',
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      };

      // Insert message and get the response with ID
      final response = await _supabase
          .from('messages')
          .insert(messageData)
          .select()
          .single();

      // Optimistically add message to local state immediately
      if (response != null && _currentRideId == rideId) {
        try {
          final newMessage = Message.fromMap(response);
          // Check if message already exists to prevent duplicates
          final existingIndex = _currentMessages.indexWhere((msg) => msg.id == newMessage.id);
          if (existingIndex == -1) {
            _currentMessages.add(newMessage);
            // Sort messages by created_at to ensure proper order
            _currentMessages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
            // Immediately update stream for instant UI feedback
            _messagesController.add(List.from(_currentMessages));
            print('📨 Optimistically added sent message to stream: ${newMessage.id}');
          }
        } catch (e) {
          print('❌ Error adding optimistic message: $e');
          // Continue anyway, realtime will handle it
        }
      }

      return true;
    } catch (e) {
      print('❌ Error sending text message: $e');
      return false;
    }
  }

  // Send an image message
  static Future<bool> sendImageMessage({
    required String rideId,
    required String receiverId,
    required File imageFile,
  }) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return false;

      // Upload image to storage
      final imageUrl = await ImageUploadService.uploadMessageImage(
        imageFile: imageFile,
        rideId: rideId,
        userId: user.id,
      );

      if (imageUrl == null) {
        print('❌ Failed to upload image');
        return false;
      }

      final now = DateTime.now().toUtc();
      final messageData = {
        'ride_id': rideId,
        'sender_id': user.id,
        'receiver_id': receiverId,
        'message_type': 'image',
        'image_url': imageUrl,
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      };

      // Insert message and get the response with ID
      final response = await _supabase
          .from('messages')
          .insert(messageData)
          .select()
          .single();

      // Optimistically add message to local state immediately
      if (response != null && _currentRideId == rideId) {
        try {
          final newMessage = Message.fromMap(response);
          // Check if message already exists to prevent duplicates
          final existingIndex = _currentMessages.indexWhere((msg) => msg.id == newMessage.id);
          if (existingIndex == -1) {
            _currentMessages.add(newMessage);
            // Sort messages by created_at to ensure proper order
            _currentMessages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
            // Immediately update stream for instant UI feedback
            _messagesController.add(List.from(_currentMessages));
            print('📨 Optimistically added sent image message to stream: ${newMessage.id}');
          }
        } catch (e) {
          print('❌ Error adding optimistic message: $e');
          // Continue anyway, realtime will handle it
        }
      }

      return true;
    } catch (e) {
      print('❌ Error sending image message: $e');
      return false;
    }
  }

  // Subscribe to realtime messages for a specific ride
  static void subscribeToMessages(String rideId) {
    // If already subscribed to the same ride, don't resubscribe
    if (_currentRideId == rideId && _isSubscribed && _currentChannel != null) {
      print('📨 Already subscribed to messages for ride: $rideId');
      return;
    }
    
    // Unsubscribe from previous channel if exists
    if (_currentChannel != null && _isSubscribed) {
      unsubscribeFromMessages(_currentRideId ?? '');
    }

    print('📨 Subscribing to messages for ride: $rideId');
    
    _currentChannel = _supabase
        .channel('messages_$rideId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'ride_id',
            value: rideId,
          ),
          callback: (payload) {
            print('📨 Realtime INSERT event received for ride: $rideId');
            print('📨 Payload: ${payload.newRecord}');
            
            try {
              final newMessage = Message.fromMap(payload.newRecord);
              print('📨 Parsed new message: ${newMessage.id} - ${newMessage.messageText}');
              
              // Check if message already exists to prevent duplicates
              final existingIndex = _currentMessages.indexWhere((msg) => msg.id == newMessage.id);
              if (existingIndex == -1) {
                _currentMessages.add(newMessage);
                // Sort messages by created_at to ensure proper order
                _currentMessages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
                print('📨 Total messages after add: ${_currentMessages.length}');
                _messagesController.add(List.from(_currentMessages));
                print('📨 Added new message to stream: ${newMessage.messageText}');
              } else {
                print('📨 Message already exists, skipping duplicate: ${newMessage.id}');
              }
            } catch (e) {
              print('❌ Error parsing new message: $e');
            }
          },
        )
        .subscribe((status, error) {
          print('📨 Subscription status: $status');
          if (error != null) {
            print('❌ Subscription error: $error');
          }
          
          if (status == RealtimeSubscribeStatus.subscribed) {
            print('📨 Successfully subscribed to messages for ride: $rideId');
            _isSubscribed = true;
          } else if (status == RealtimeSubscribeStatus.timedOut) {
            print('❌ Subscription timed out for ride: $rideId');
            _isSubscribed = false;
          } else if (status == RealtimeSubscribeStatus.channelError) {
            print('❌ Channel error for ride: $rideId, error: $error');
            _isSubscribed = false;
          } else if (status == RealtimeSubscribeStatus.closed) {
            print('📨 Subscription closed for ride: $rideId');
            _isSubscribed = false;
          }
        });
    
    _currentRideId = rideId;
  }

  // Unsubscribe from realtime messages
  static void unsubscribeFromMessages(String rideId) {
    try {
      if (_currentChannel != null) {
        print('📨 Unsubscribing from messages for ride: $rideId');
        _currentChannel!.unsubscribe();
        _supabase.removeChannel(_currentChannel!);
        _currentChannel = null;
        _isSubscribed = false;
        print('📨 Successfully unsubscribed from messages');
      }
    } catch (e) {
      print('❌ Error unsubscribing from messages: $e');
    }
  }

  // Clear current messages
  static void clearMessages() {
    _currentMessages.clear();
    _currentRideId = null;
    _messagesController.add([]);
  }

  // Check if currently subscribed
  static bool get isSubscribed => _isSubscribed;

  // Get current ride ID
  static String? get currentRideId => _currentRideId;

  // Get current user ID
  static String? getCurrentUserId() {
    return _supabase.auth.currentUser?.id;
  }

  // Check if message is from current user
  static bool isFromCurrentUser(Message message) {
    final currentUserId = getCurrentUserId();
    return currentUserId != null && message.senderId == currentUserId;
  }

  // Format message time
  static String formatMessageTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays > 0) {
      return '${dateTime.day}/${dateTime.month}';
    } else if (difference.inHours > 0) {
      return '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }

  // Dispose resources
  static void dispose() {
    _messagesController.close();
  }
}
