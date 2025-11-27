import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:photo_view/photo_view.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:easy_localization/easy_localization.dart';

import 'services/messaging_service.dart';

class ChatPage extends StatefulWidget {
  final String rideId;
  final String riderName;
  final String driverName;

  const ChatPage({
    super.key,
    required this.rideId,
    required this.riderName,
    required this.driverName,
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with WidgetsBindingObserver {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _picker = ImagePicker();

  List<Message> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  bool _isAppActive = true;

  String riderFullName = '';
  String? riderAvatarUrl;
  String? driverAvatarUrl;

  StreamSubscription<List<Message>>? _messagesSubscription;
  Timer? _fallbackRefreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bootstrapChat();
  }

  Future<void> _bootstrapChat() async {
    await _loadParticipants();
    await _loadInitialMessages();
    _listenToRealtimeStream();
    MessagingService.subscribeToMessages(widget.rideId);
    _startFallbackRefresh();
  }

  Future<void> _loadParticipants() async {
    try {
      final rideResponse = await Supabase.instance.client
          .from('ride_requests')
          .select('rider_id, driver_id')
          .eq('id', widget.rideId)
          .single();

      final riderId = rideResponse['rider_id'] as String;
      final driverId = rideResponse['driver_id'] as String?;

      final riderProfile = await Supabase.instance.client
          .from('profiles')
          .select('full_name, avatar_url')
          .eq('id', riderId)
          .single();

      String? driverAvatar;
      if (driverId != null) {
        final driverProfile = await Supabase.instance.client
            .from('profiles')
            .select('avatar_url')
            .eq('id', driverId)
            .maybeSingle();
        driverAvatar = driverProfile?['avatar_url'] as String?;
      }

      if (!mounted) return;
      setState(() {
        riderFullName = (riderProfile['full_name'] as String?) ?? widget.riderName;
        riderAvatarUrl = riderProfile['avatar_url'] as String?;
        driverAvatarUrl = driverAvatar;
      });
    } catch (e) {
      debugPrint('❌ Error loading participants: $e');
      if (!mounted) return;
      setState(() {
        riderFullName = widget.riderName;
        riderAvatarUrl = null;
        driverAvatarUrl = null;
      });
    }
  }

  Future<void> _loadInitialMessages() async {
    setState(() {
      _isLoading = true;
    });

    final initialMessages = await MessagingService.getMessages(
      widget.rideId,
      updateStream: true,
    );

    if (!mounted) return;
    setState(() {
      _messages = initialMessages;
      _isLoading = false;
    });
    // Wait for ListView to build before scrolling
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 100), () {
        _jumpToBottom();
      });
    });
  }

  void _listenToRealtimeStream() {
    _messagesSubscription?.cancel();
    _messagesSubscription = MessagingService.messagesStream.listen((incoming) {
      if (!mounted) return;
      if (MessagingService.currentRideId != widget.rideId) return;

      final hasChanges = incoming.length != _messages.length ||
          incoming.isEmpty ||
          _messages.isEmpty ||
          incoming.last.id != _messages.last.id;

      if (hasChanges) {
        setState(() {
          _messages = List.from(incoming);
        });
        // Ensure ListView layout is complete before scrolling
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          // Wait for ListView to complete its layout calculation
          Future.delayed(const Duration(milliseconds: 200), () {
            if (mounted) {
              _jumpToBottom();
            }
          });
        });
      }
    });
  }

  void _startFallbackRefresh() {
    _fallbackRefreshTimer?.cancel();
    _fallbackRefreshTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (!_isAppActive || !mounted) return;
      await MessagingService.getMessages(widget.rideId, updateStream: true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _isAppActive = true;
      MessagingService.subscribeToMessages(widget.rideId);
      _startFallbackRefresh();
      MessagingService.getMessages(widget.rideId, updateStream: true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _isAppActive = false;
      _fallbackRefreshTimer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _messagesSubscription?.cancel();
    _fallbackRefreshTimer?.cancel();
    MessagingService.unsubscribeFromMessages(widget.rideId);
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _jumpToBottom() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients || !mounted) return;
      try {
        final maxScroll = _scrollController.position.maxScrollExtent;
        if (maxScroll > 0) {
          _scrollController.animateTo(
            maxScroll,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        } else {
          // If maxScrollExtent is 0, wait a bit and try again
          Future.delayed(const Duration(milliseconds: 100), () {
            if (!_scrollController.hasClients || !mounted) return;
            try {
              final newMaxScroll = _scrollController.position.maxScrollExtent;
              if (newMaxScroll > 0) {
                _scrollController.jumpTo(newMaxScroll);
              }
            } catch (_) {
              // Ignore if still fails
            }
          });
        }
      } catch (e) {
        // If animateTo fails, try jumpTo as fallback
        try {
          if (_scrollController.hasClients && mounted) {
            _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
          }
        } catch (_) {
          // Ignore if still fails
        }
      }
    });
  }

  Future<void> _handleSendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() {
      _isSending = true;
    });

    _messageController.clear();

    try {
      final rideResponse = await Supabase.instance.client
          .from('ride_requests')
          .select('rider_id, driver_id')
          .eq('id', widget.rideId)
          .single();

      final currentUserId = Supabase.instance.client.auth.currentUser?.id;
      final riderId = rideResponse['rider_id'];
      final driverId = rideResponse['driver_id'];
      final receiverId = currentUserId == riderId ? driverId : riderId;

      await MessagingService.sendTextMessage(
        rideId: widget.rideId,
        receiverId: receiverId,
        messageText: text,
      );
      
      // Scroll to bottom after sending message
      _jumpToBottom();
    } catch (e) {
      debugPrint('❌ Error sending message: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to send message'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
        });
      }
    }
  }

  Future<void> _handleSendImage() async {
    if (_isSending) return;

    try {
      final image = await _picker.pickImage(source: ImageSource.gallery);
      if (image == null) return;

      setState(() {
        _isSending = true;
      });

      final rideResponse = await Supabase.instance.client
          .from('ride_requests')
          .select('rider_id, driver_id')
          .eq('id', widget.rideId)
          .single();

      final currentUserId = Supabase.instance.client.auth.currentUser?.id;
      final riderId = rideResponse['rider_id'];
      final driverId = rideResponse['driver_id'];
      final receiverId = currentUserId == riderId ? driverId : riderId;

      final success = await MessagingService.sendImageMessage(
        rideId: widget.rideId,
        receiverId: receiverId,
        imageFile: File(image.path),
      );

      if (success) {
        // Scroll to bottom after sending image
        _jumpToBottom();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to send image'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      debugPrint('❌ Error sending image: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to send image'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back, color: Colors.black87),
        ),
        title: _buildAppBarTitle(),
        actions: [
          IconButton(
            icon: const Icon(Icons.cancel, color: Colors.red),
            tooltip: 'Cancel Ride',
            onPressed: _showCancelRideDialog,
          ),
          IconButton(
            icon: const Icon(Icons.phone, color: Colors.black87),
            onPressed: _showContactOptions,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _messages.isEmpty
                      ? _buildEmptyState()
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.all(16),
                          itemCount: _messages.length,
                          reverse: false,
                          shrinkWrap: false,
                          itemBuilder: (context, index) {
                            return _buildMessageBubble(_messages[index]);
                          },
                        ),
            ),
            _buildMessageInput(),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBarTitle() {
    final displayName = riderFullName.isNotEmpty ? riderFullName : widget.riderName;

    return Row(
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: const Color(0xFF99CFCF),
          backgroundImage: riderAvatarUrl != null && riderAvatarUrl!.isNotEmpty
              ? NetworkImage(riderAvatarUrl!)
              : null,
          child: riderAvatarUrl == null || riderAvatarUrl!.isEmpty
              ? Text(
                  displayName.isNotEmpty ? displayName[0].toUpperCase() : 'R',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                )
              : null,
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              displayName,
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
            Text(
              'Ride Chat',
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.chat_bubble_outline, size: 80, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(
            'No Messages Yet',
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Start a conversation with $riderFullName',
            style: GoogleFonts.poppins(
              fontSize: 14,
              color: Colors.grey[500],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(Message message) {
    final isMe = MessagingService.isFromCurrentUser(message);
    final messageText = message.messageText;
    final maxBubbleWidth = MediaQuery.of(context).size.width * 0.75;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!isMe) ...[
            CircleAvatar(
              radius: 16,
              backgroundColor: const Color(0xFF99CFCF),
              backgroundImage: riderAvatarUrl != null && riderAvatarUrl!.isNotEmpty
                  ? NetworkImage(riderAvatarUrl!)
                  : null,
              child: riderAvatarUrl == null || riderAvatarUrl!.isEmpty
                  ? Text(
                      riderFullName.isNotEmpty ? riderFullName[0].toUpperCase() : 'R',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Align(
              alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxBubbleWidth),
                child: IntrinsicWidth(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isMe ? const Color(0xFF99CFCF) : Colors.white,
                      borderRadius: BorderRadius.circular(20).copyWith(
                        bottomLeft:
                            isMe ? const Radius.circular(20) : const Radius.circular(4),
                        bottomRight:
                            isMe ? const Radius.circular(4) : const Radius.circular(20),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (message.messageType == 'text' && messageText != null)
                          Text(
                            messageText,
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              color: isMe ? Colors.white : Colors.black87,
                            ),
                            softWrap: true,
                          )
                      else if (message.messageType == 'image' &&
                          message.imageUrl != null)
                        GestureDetector(
                          onTap: () => _showFullScreenImage(message.imageUrl!),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              message.imageUrl!,
                              width: 220,
                              height: 220,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 220,
                                height: 220,
                                color: Colors.grey[300],
                                child: const Icon(Icons.broken_image),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.bottomRight,
                          child: Text(
                            MessagingService.formatMessageTime(message.createdAt),
                            style: GoogleFonts.poppins(
                              fontSize: 10,
                              color: isMe ? Colors.white70 : Colors.grey[500],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (isMe) ...[
            const SizedBox(width: 8),
            CircleAvatar(
              radius: 16,
              backgroundColor: const Color(0xFF99CFCF),
              backgroundImage: driverAvatarUrl != null && driverAvatarUrl!.isNotEmpty
                  ? NetworkImage(driverAvatarUrl!)
                  : null,
              child: driverAvatarUrl == null || driverAvatarUrl!.isEmpty
                  ? Text(
                      widget.driverName.isNotEmpty
                          ? widget.driverName[0].toUpperCase()
                          : 'D',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    )
                  : null,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMessageInput() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 6,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: _handleSendImage,
            icon: Icon(
              Icons.image,
              color: _isSending ? Colors.grey : const Color(0xFF99CFCF),
            ),
          ),
          Expanded(
            child: TextField(
              controller: _messageController,
              enabled: !_isSending,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _handleSendMessage(),
              decoration: InputDecoration(
                hintText: 'Type a message...',
                hintStyle: GoogleFonts.poppins(color: Colors.grey[500]),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(color: Colors.grey[300]!),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(color: Colors.grey[300]!),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: const BorderSide(color: Color(0xFF99CFCF)),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _handleSendMessage,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _isSending ? Colors.grey : const Color(0xFF99CFCF),
                shape: BoxShape.circle,
              ),
              child: _isSending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Icon(Icons.send, color: Colors.white, size: 20),
            ),
          ),
        ],
      ),
    );
  }

  void _showFullScreenImage(String imageUrl) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            iconTheme: const IconThemeData(color: Colors.white),
            title: Text(
              'Photo',
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          body: PhotoView(
            imageProvider: NetworkImage(imageUrl),
            minScale: PhotoViewComputedScale.contained,
            maxScale: PhotoViewComputedScale.covered * 2,
          ),
        ),
      ),
    );
  }

  void _showContactOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'contact_rider'.tr(namedArgs: {'name': widget.riderName}),
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 20),
            _buildContactOption(
              icon: Icons.phone,
              title: 'call'.tr(),
              subtitle: 'make_phone_call'.tr(),
              color: Colors.green,
              onTap: _makePhoneCall,
            ),
            const SizedBox(height: 12),
            _buildContactOption(
              icon: Icons.message,
              title: 'whatsapp'.tr(),
              subtitle: 'send_whatsapp_message'.tr(),
              color: Colors.green[600]!,
              onTap: _openWhatsApp,
            ),
            const SizedBox(height: 12),
            _buildContactOption(
              icon: Icons.chat,
              title: 'viber'.tr(),
              subtitle: 'send_viber_message'.tr(),
              color: Colors.purple,
              onTap: _openViber,
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildContactOption({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        Navigator.of(context).pop();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios, size: 14),
          ],
        ),
      ),
    );
  }

  Future<void> _makePhoneCall() async {
    try {
      final rideResponse = await Supabase.instance.client
          .from('ride_requests')
          .select('rider_id')
          .eq('id', widget.rideId)
          .single();

      final riderProfile = await Supabase.instance.client
          .from('profiles')
          .select('phone_number')
          .eq('id', rideResponse['rider_id'])
          .single();

      final phoneNumber = riderProfile['phone_number'] as String?;

      if (phoneNumber != null && phoneNumber.isNotEmpty) {
        final uri = Uri(scheme: 'tel', path: phoneNumber);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri);
        } else {
          _showErrorSnackBar('Cannot make phone call');
        }
      } else {
        _showErrorSnackBar('Phone number not available');
      }
    } catch (e) {
      debugPrint('❌ Error making phone call: $e');
      _showErrorSnackBar('Failed to make phone call');
    }
  }

  Future<void> _openWhatsApp() async {
    try {
      final rideResponse = await Supabase.instance.client
          .from('ride_requests')
          .select('rider_id')
          .eq('id', widget.rideId)
          .single();

      final riderProfile = await Supabase.instance.client
          .from('profiles')
          .select('phone_number')
          .eq('id', rideResponse['rider_id'])
          .single();

      final phoneNumber = riderProfile['phone_number'] as String?;
      if (phoneNumber == null || phoneNumber.isEmpty) {
        _showErrorSnackBar('Phone number not available');
        return;
      }

      var cleanNumber = phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
      if (!cleanNumber.startsWith('+')) {
        cleanNumber = '+$cleanNumber';
      }

      final uri = Uri.parse('https://wa.me/$cleanNumber');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        _showErrorSnackBar('WhatsApp not installed');
      }
    } catch (e) {
      debugPrint('❌ Error opening WhatsApp: $e');
      _showErrorSnackBar('Failed to open WhatsApp');
    }
  }

  Future<void> _openViber() async {
    try {
      final rideResponse = await Supabase.instance.client
          .from('ride_requests')
          .select('rider_id')
          .eq('id', widget.rideId)
          .single();

      final riderProfile = await Supabase.instance.client
          .from('profiles')
          .select('phone_number')
          .eq('id', rideResponse['rider_id'])
          .single();

      final phoneNumber = riderProfile['phone_number'] as String?;
      if (phoneNumber == null || phoneNumber.isEmpty) {
        _showErrorSnackBar('Phone number not available');
        return;
      }

      var cleanNumber = phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
      if (!cleanNumber.startsWith('+')) {
        cleanNumber = '+$cleanNumber';
      }

      final uri = Uri.parse('viber://chat?number=$cleanNumber');
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        _showErrorSnackBar('Viber not installed');
      }
    } catch (e) {
      debugPrint('❌ Error opening Viber: $e');
      _showErrorSnackBar('Failed to open Viber');
    }
  }

  void _showCancelRideDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(
          'Cancel Ride',
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Text(
          'Are you sure you want to cancel this ride? This action cannot be undone.',
          style: GoogleFonts.poppins(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              'Keep Ride',
              style: GoogleFonts.poppins(color: Colors.grey[600]),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _cancelRide();
            },
            child: Text(
              'Cancel Ride',
              style: GoogleFonts.poppins(color: Colors.red, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _cancelRide() async {
    try {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              ),
              const SizedBox(width: 16),
              Text(
                'Cancelling ride...',
                style: GoogleFonts.poppins(),
              ),
            ],
          ),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 3),
        ),
      );

      await Supabase.instance.client
          .from('ride_requests')
          .update({
            'status': 'cancelled',
            'cancelled_at': DateTime.now().toIso8601String(),
            'cancelled_by': 'driver',
          })
          .eq('id', widget.rideId);

      try {
        await Supabase.instance.client.functions.invoke(
          'release-discount',
          body: {'ride_id': widget.rideId},
        );
      } catch (e) {
        debugPrint('❌ Error releasing discount: $e');
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Ride cancelled successfully',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: Colors.red,
        ),
      );

      Future.delayed(const Duration(milliseconds: 800), () {
        if (mounted) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      });
    } catch (e) {
      debugPrint('❌ Error cancelling ride: $e');
      if (mounted) {
        _showErrorSnackBar('Failed to cancel ride');
      }
    }
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
      ),
    );
  }
}

