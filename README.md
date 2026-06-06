# OhPa

A two-way daily voice check-in app. A familiar (pre-cloned) voice asks how you
are; your spoken answer becomes a 0–100 well-being score plus an editable share
message, and a paired partner sees your honest update in real time.

- **Deterministic core** (pure Dart, fully unit-tested): scoring, share-message
  composition, alerting, mock wearable, keyword-fallback analysis.
- **I/O adapters**: ElevenLabs (voice playback), Google Gemini (transcript →
  structured analysis), on-device Whisper (speech-to-text, canned fallback), and
  Supabase (anonymous auth, pair-code relationships, realtime sync).

Raw audio and transcripts never leave the device.

## Setup

```bash
cp lib/config/secrets.example.dart lib/config/secrets.dart   # fill in real keys
flutter pub get
flutter test          # deterministic core
flutter run           # on a connected Android/iOS device
```

`lib/config/secrets.dart` is git-ignored. A `demoMode` toggle uses canned input
so the full loop runs with no mic or network.
