import 'package:flutter_tts/flutter_tts.dart';

import '../core/config/app_config.dart';

/// Phản hồi giọng nói tiếng Việt, có cooldown để không nói dồn dập.
class TtsService {
  final _tts = FlutterTts();
  final Map<String, DateTime> _lastSpoken = {};
  DateTime _lastAny = DateTime.fromMillisecondsSinceEpoch(0);
  bool enabled = true;

  Future<void> init() async {
    await _tts.setLanguage('vi-VN');
    await _tts.setSpeechRate(0.5);
    await _tts.setVolume(1);
  }

  void speak(String text, {bool force = false}) {
    if (!enabled || text.isEmpty) return;
    final now = DateTime.now();
    if (!force) {
      final last = _lastSpoken[text];
      if (last != null && now.difference(last) < AppConfig.ttsCooldown) return;
      if (now.difference(_lastAny).inMilliseconds < 1500) return;
    }
    _lastSpoken[text] = now;
    _lastAny = now;
    _tts.speak(text);
  }

  Future<void> stop() => _tts.stop();
}
