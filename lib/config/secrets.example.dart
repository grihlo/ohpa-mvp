/// Copy this file to `secrets.dart` and fill in real values.
/// `secrets.dart` is git-ignored and must never be committed.
class Secrets {
  // Supabase: Project Settings -> API (use the publishable key, sb_publishable_...)
  static const String supabaseUrl = 'https://YOUR-PROJECT.supabase.co';
  static const String supabasePublishableKey = 'sb_publishable_YOUR-KEY';

  // Google Gemini (free tier): https://aistudio.google.com/apikey
  static const String geminiApiKey = 'YOUR-GEMINI-KEY';
  static const String geminiBaseUrl =
      'https://generativelanguage.googleapis.com/v1beta/openai';
  static const String geminiModel = 'gemini-2.0-flash';

  // ElevenLabs: https://elevenlabs.io  (pre-clone the voice once before the demo)
  static const String elevenLabsApiKey = 'YOUR-ELEVENLABS-KEY';
  static const String elevenLabsVoiceId = 'YOUR-PRECLONED-VOICE-ID';

  // Demo toggle: true => use CannedTranscriber instead of the live mic/Whisper.
  static const bool demoMode = true;
}
