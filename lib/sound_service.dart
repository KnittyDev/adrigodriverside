import 'package:audioplayers/audioplayers.dart';

class SoundService {
  static final SoundService _instance = SoundService._internal();
  factory SoundService() => _instance;
  SoundService._internal();

  final AudioPlayer _audioPlayer = AudioPlayer();

  // Play new ride request sound
  Future<void> playNewRequestSound() async {
    try {
      await _audioPlayer.play(AssetSource('sounds/new.mp3'));
    } catch (e) {
      print('Error playing new request sound: $e');
    }
  }

  // Play notification sound
  Future<void> playNotificationSound() async {
    try {
      await _audioPlayer.play(AssetSource('sounds/new.mp3'));
    } catch (e) {
      print('Error playing notification sound: $e');
    }
  }

  // Play new message sound
  Future<void> playNewMessageSound() async {
    try {
      await _audioPlayer.play(AssetSource('sounds/newmessage.mp3'));
    } catch (e) {
      print('Error playing new message sound: $e');
    }
  }

  // Dispose audio player
  void dispose() {
    _audioPlayer.dispose();
  }
}

