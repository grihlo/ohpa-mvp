import 'package:whisper_ggml/whisper_ggml.dart';
import 'transcriber.dart';

class WhisperTranscriber implements Transcriber {
  final WhisperController _controller = WhisperController();
  final WhisperModel _model;
  final Transcriber _fallback;

  WhisperTranscriber({
    WhisperModel model = WhisperModel.base,
    Transcriber? fallback,
    // ignore: prefer_initializing_formals -- keep the public `model:` arg name
  })  : _model = model,
        _fallback = fallback ?? CannedTranscriber();

  @override
  Future<String> transcribe(String audioPath) async {
    if (audioPath.isEmpty) return _fallback.transcribe(audioPath);
    try {
      // Ensures the ggml model is present (downloads on first run).
      await _controller.downloadModel(_model);
      final res = await _controller.transcribe(
        model: _model,
        audioPath: audioPath,
        lang: 'en',
      );
      final text = res?.transcription.text.trim() ?? '';
      return text.isEmpty ? await _fallback.transcribe(audioPath) : text;
    } catch (_) {
      return _fallback.transcribe(audioPath);
    }
  }
}
