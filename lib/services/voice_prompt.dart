import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart' show md5;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import '../config/secrets.dart';

class VoicePrompt {
  final AudioPlayer _player = AudioPlayer();

  /// Fetch (or reuse cached) ElevenLabs audio for [question] in [voiceId], then play.
  Future<void> play(String question, {String? voiceId}) async {
    final id = voiceId ?? Secrets.elevenLabsVoiceId;
    final file = await _cachedFile(question, id);
    if (!await file.exists()) {
      final bytes = await _fetch(question, id);
      if (bytes == null) return; // fail soft: no audio, demo continues silently
      await file.writeAsBytes(bytes);
    }
    await _player.play(DeviceFileSource(file.path));
  }

  Future<File> _cachedFile(String question, String voiceId) async {
    final dir = await getApplicationCacheDirectory();
    final key = md5.convert(utf8.encode('$voiceId::$question')).toString();
    return File('${dir.path}/tether_voice_$key.mp3');
  }

  Future<List<int>?> _fetch(String question, String voiceId) async {
    try {
      final res = await http
          .post(
            Uri.parse('https://api.elevenlabs.io/v1/text-to-speech/$voiceId'),
            headers: {
              'xi-api-key': Secrets.elevenLabsApiKey,
              'Content-Type': 'application/json',
              'Accept': 'audio/mpeg',
            },
            body: jsonEncode({
              'text': question,
              'model_id': 'eleven_multilingual_v2',
            }),
          )
          .timeout(const Duration(seconds: 15));
      return res.statusCode == 200 ? res.bodyBytes : null;
    } catch (_) {
      return null;
    }
  }

  void dispose() => _player.dispose();
}
