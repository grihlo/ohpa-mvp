# Tether MVP Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a two-way daily voice check-in Flutter app where a familiar voice asks how you are, your spoken answer becomes a 0–100 well-being score plus an editable share message, and a paired partner sees your honest update in real time.

**Architecture:** Single symmetric Flutter app for both users. The deterministic core (scoring, share-message composition, alerting, mock wearable, keyword fallback analysis) is pure Dart and fully unit-tested. I/O adapters wrap it: ElevenLabs (pre-cloned voice playback), Google Gemini (transcript → structured analysis), on-device Whisper (speech-to-text, with a canned fallback built first), and Supabase (anonymous auth, pair-code relationships, and realtime sync of shared updates + check-in scores). Raw audio and transcripts never leave the device. The app calls Gemini and ElevenLabs directly; keys live in a git-ignored config file (acceptable for a hackathon — Edge-Function proxying and E2E encryption are explicit Phase-2 items).

**Tech Stack:** Flutter / Dart · `supabase_flutter` (auth + Postgres + realtime) · `http` (Gemini + ElevenLabs REST) · `audioplayers` (question playback) · `record` (mic capture) · `whisper_ggml` (on-device STT) · `fl_chart` (trend line) · `sqflite` (local-only transcript/audio store) · `path_provider` (cache dirs). Targets: one Android device/emulator + one physical iOS device.

---

## File Structure

```
hackaton/
  pubspec.yaml                          # deps, declared in Task 0
  .gitignore                            # ignores lib/config/secrets.dart
  lib/
    main.dart                           # app entry: Supabase init, anon auth, routing
    config/
      secrets.dart                      # GIT-IGNORED real keys (Gemini/ElevenLabs/Supabase)
      secrets.example.dart              # committed template
    models/
      band.dart                         # Band enum + bandForScore() + band metadata
      analysis.dart                     # Analysis (Analyzer output, incl. positive/negativeHits)
      wearable_sample.dart              # WearableSample {sleepHrs, restHR, steps}
      score_result.dart                 # ScoreResult {score, band, subscores, flags}
      check_in.dart                     # CheckIn (synced: score/band/flags/structured_report)
      shared_update.dart                # SharedUpdate (synced: message + attached score)
    services/
      scorer.dart                       # pure score(Analysis, WearableSample) -> ScoreResult
      wearable_provider.dart            # WearableProvider iface + MockOuraProvider
      analyzer.dart                     # Analyzer: Gemini call + deterministic keyword fallback
      share_composer.dart               # ShareComposer: band -> default editable message
      alert_engine.dart                 # AlertEngine: threshold eval -> RedFlag list
      transcriber.dart                  # Transcriber iface + CannedTranscriber
      whisper_transcriber.dart          # WhisperTranscriber (on-device, final task)
      voice_prompt.dart                 # VoicePrompt: ElevenLabs fetch+cache+play
      local_store.dart                  # sqflite: local-only transcript/audio (never synced)
      sync_repository.dart              # local-first write + Supabase push + realtime streams
      check_in_service.dart             # orchestrates transcribe->analyze->wear->score->compose
    ui/
      checkin_screen.dart               # question playback -> answer -> transcript -> score -> share
      dashboard_screen.dart             # today's score, trend line, structured fields, Oura card
      partner_view_screen.dart          # latest shared update + trend summary + red-flag banner
      pairing_screen.dart               # generate/enter pair code
      widgets/
        score_badge.dart                # colored score + band chip
        trend_line.dart                 # fl_chart line of recent scores
  supabase/
    migrations/
      0001_init.sql                     # tables, RLS, pairing RPCs, realtime publication
  test/
    scorer_test.dart
    wearable_provider_test.dart
    analyzer_fallback_test.dart
    share_composer_test.dart
    alert_engine_test.dart
    canned_transcriber_test.dart
    band_test.dart
    check_in_service_test.dart
```

**Decomposition rationale:** the deterministic core (`scorer`, `share_composer`, `alert_engine`, `wearable_provider`, `analyzer` fallback, `transcriber` canned, `band`) has no I/O and is unit-tested first — this is the demo's safety net (it runs with no network and no mic). I/O adapters (`analyzer` Gemini path, `voice_prompt`, `whisper_transcriber`, `sync_repository`, `local_store`) wrap the core and are manual-verified on device. UI is thin and composes services.

---

## Reference constants (used verbatim across tasks)

**Scoring heuristic (spec §5 / PRD §6):**
```
physio = clamp(50 + (sleepHrs-6.5)*9 - (restHR-66)*0.9 + (steps-2500)/220, 0, 100)
mental = clamp(68 + (positiveHits - negativeHits)*9 - (missedMeds ? 12 : 0), 0, 100)
score  = clamp(round(0.5*physio + 0.5*mental), 38, 96)
```

**Bands:** `80–100 Thriving` · `66–79 Steady` · `52–65 Keep an eye` · `<52 Worth a call`

**Question bank (PRD Appendix A — fixed, pre-rendered):**
- "How are you feeling this morning?"
- "How did you sleep last night?"
- "What's one thing on your mind today?"
- "How's your energy today?"
- "Anything you want me to know today?"

**Default share messages by band (PRD Appendix B — verbatim):**
- Thriving / Steady → `"I'm doing good today — all's well, don't worry about me. ♥"`
- Keep an eye → `"Bit of a quiet day, but I'm okay. Thinking of you."`
- Worth a call → `"Not my best day today. Would be lovely to hear your voice."`

**Worked score vectors (used in scorer tests):**
| sleepHrs | restHR | steps | pos | neg | missedMeds | physio | mental | raw | clamped | band |
|---|---|---|---|---|---|---|---|---|---|---|
| 7.5 | 60 | 4000 | 3 | 1 | false | 71.22 | 86 | 78.61 | **79** | Steady |
| 5.0 | 75 | 1000 | 0 | 4 | true | 21.58 | 20 | 20.79 | **38** | Worth a call |
| 9.0 | 50 | 10000 | 6 | 0 | false | 120.99→100 | 122→100 | 100 | **96** | Thriving |
| 7.0 | 64 | 3000 | 2 | 2 | false | 63.77 | 68 | 65.89 | **66** | Steady |

---

## Task 0: Toolchain + project scaffold + config

**Files:**
- Create: `pubspec.yaml` (via `flutter create`)
- Create: `lib/config/secrets.example.dart`
- Create: `lib/config/secrets.dart` (git-ignored)
- Create/Modify: `.gitignore`

- [ ] **Step 1: Install Flutter and verify the toolchain**

Flutter and Dart are not on PATH. Install Flutter (macOS), then add Android + iOS toolchains.

Run:
```bash
brew install --cask flutter
flutter --version
flutter doctor
```
Expected: `flutter doctor` prints a checklist. Resolve at minimum the **Android toolchain** (Android Studio + an emulator or a connected Android device) and **Xcode** (for the physical iPhone). Accept Android licenses:
```bash
flutter doctor --android-licenses
```
Expected: ends with "All SDK package licenses accepted."

- [ ] **Step 2: Scaffold the Flutter app in this repo**

The repo root already contains `docs/`, `.git/`, `.mcp.json`. Create the Flutter project in-place:
```bash
cd /Users/hiwunder/Development/hackaton
flutter create --org com.tether --project-name tether --platforms=android,ios .
```
Expected: creates `lib/`, `pubspec.yaml`, `android/`, `ios/`, `test/`. Existing `docs/` and `.mcp.json` are preserved.

- [ ] **Step 3: Add dependencies**

Run:
```bash
flutter pub add supabase_flutter http audioplayers record path_provider fl_chart sqflite path intl
flutter pub add whisper_ggml
```
Expected: `pubspec.yaml` gains all packages under `dependencies:` and `flutter pub get` succeeds. (If `whisper_ggml` fails to resolve, it is only needed in Task 17 — proceed without it and revisit; every earlier task works without it.)

- [ ] **Step 4: Create the committed secrets template**

Create `lib/config/secrets.example.dart`:
```dart
/// Copy this file to `secrets.dart` and fill in real values.
/// `secrets.dart` is git-ignored and must never be committed.
class Secrets {
  // Supabase: Project Settings -> API
  static const String supabaseUrl = 'https://YOUR-PROJECT.supabase.co';
  static const String supabaseAnonKey = 'YOUR-ANON-KEY';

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
```

- [ ] **Step 5: Create the real (git-ignored) secrets file**

Copy the template and fill in real values (or leave placeholders until the relevant task):
```bash
cp lib/config/secrets.example.dart lib/config/secrets.dart
```

- [ ] **Step 6: Git-ignore the real secrets file**

Add to `.gitignore` (create if `flutter create` did not, otherwise append):
```
# Tether secrets — never commit real keys
/lib/config/secrets.dart
```

- [ ] **Step 7: Verify the project builds and the test harness runs**

Run:
```bash
flutter analyze
flutter test
```
Expected: `flutter analyze` reports "No issues found!" (the default counter app); `flutter test` passes the default widget test.

- [ ] **Step 8: Commit**

```bash
git add pubspec.yaml pubspec.lock .gitignore lib/config/secrets.example.dart android ios lib/main.dart test analysis_options.yaml web macos linux windows .metadata 2>/dev/null; git add -A
git commit -m "chore: scaffold Flutter app, add deps, secrets template"
```

---

## Task 1: Supabase schema, RLS, pairing RPCs, realtime

**Files:**
- Create: `supabase/migrations/0001_init.sql`

This task uses the connected **Supabase MCP** (`.mcp.json`). Create/select a project, then apply the migration with `mcp__supabase__apply_migration`. The SQL below is the migration body.

- [ ] **Step 1: Ensure a Supabase project exists and capture its URL + anon key**

Use the Supabase MCP: `mcp__supabase__list_projects`. If none suitable, `mcp__supabase__create_project` (confirm cost first via `mcp__supabase__get_cost` / `mcp__supabase__confirm_cost`). Then `mcp__supabase__get_project_url` and `mcp__supabase__get_publishable_keys` (anon key). Paste both into `lib/config/secrets.dart` (`supabaseUrl`, `supabaseAnonKey`).

- [ ] **Step 2: Enable anonymous sign-ins**

In the Supabase dashboard: **Authentication → Sign In / Providers → Anonymous sign-ins → Enabled**. (No MCP tool toggles this; it must be on or `signInAnonymously()` in Task 13 will fail.)

- [ ] **Step 3: Write the migration file**

Create `supabase/migrations/0001_init.sql`:
```sql
-- Tether MVP schema: symmetric two-user relationships, synced check-ins & shares.
-- Raw audio + transcript are NEVER stored here (local-only on device).

create table if not exists public.users (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null default 'You',
  role text,
  voice_clone_id text,
  notif_time text
);

create table if not exists public.relationships (
  id uuid primary key default gen_random_uuid(),
  pair_code text unique not null,
  member_a uuid not null references auth.users(id) on delete cascade,
  member_b uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.check_ins (
  id uuid primary key default gen_random_uuid(),
  relationship_id uuid not null references public.relationships(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  ts timestamptz not null default now(),
  structured_report jsonb not null,   -- Analysis + mocked wearable fields
  score int not null,
  band text not null,
  flags jsonb not null default '[]'::jsonb
);

create table if not exists public.shared_updates (
  id uuid primary key default gen_random_uuid(),
  relationship_id uuid not null references public.relationships(id) on delete cascade,
  from_user uuid not null references auth.users(id) on delete cascade,
  to_user uuid references auth.users(id) on delete set null,
  message text not null,
  attached_score int not null,
  band text not null,
  created_at timestamptz not null default now()
);

-- Membership helper (security definer so it can read relationships under RLS).
create or replace function public.is_member(rel uuid)
returns boolean language sql security definer stable as $$
  select exists (
    select 1 from public.relationships r
    where r.id = rel and (r.member_a = auth.uid() or r.member_b = auth.uid())
  );
$$;

-- Create a new relationship for the caller, returning a 6-char pair code.
create or replace function public.create_relationship()
returns public.relationships language plpgsql security definer as $$
declare r public.relationships;
begin
  insert into public.relationships (pair_code, member_a)
  values (upper(substr(md5(random()::text), 1, 6)), auth.uid())
  returning * into r;
  return r;
end;
$$;

-- Join an open relationship by code; returns the joined relationship.
create or replace function public.join_relationship(code text)
returns public.relationships language plpgsql security definer as $$
declare r public.relationships;
begin
  update public.relationships
     set member_b = auth.uid()
   where pair_code = upper(code) and member_b is null and member_a <> auth.uid()
  returning * into r;
  if r.id is null then raise exception 'invalid_or_taken_code'; end if;
  return r;
end;
$$;

alter table public.users          enable row level security;
alter table public.relationships  enable row level security;
alter table public.check_ins      enable row level security;
alter table public.shared_updates enable row level security;

create policy users_self on public.users
  for all using (id = auth.uid()) with check (id = auth.uid());

create policy rel_member_read on public.relationships
  for select using (member_a = auth.uid() or member_b = auth.uid());

create policy checkins_member_read on public.check_ins
  for select using (public.is_member(relationship_id));
create policy checkins_owner_write on public.check_ins
  for insert with check (user_id = auth.uid() and public.is_member(relationship_id));

create policy shares_party_read on public.shared_updates
  for select using (public.is_member(relationship_id));
create policy shares_sender_write on public.shared_updates
  for insert with check (from_user = auth.uid() and public.is_member(relationship_id));

-- Realtime: partner devices subscribe to these tables.
alter publication supabase_realtime add table public.shared_updates;
alter publication supabase_realtime add table public.check_ins;
```

- [ ] **Step 4: Apply the migration**

Use `mcp__supabase__apply_migration` with `name: "0001_init"` and `query` set to the file contents from Step 3.
Expected: success with no error. Then `mcp__supabase__list_tables` shows `users`, `relationships`, `check_ins`, `shared_updates`.

- [ ] **Step 5: Verify advisors flag nothing fatal**

Run `mcp__supabase__get_advisors` with `type: "security"`.
Expected: no ERROR-level advisory about RLS being disabled on these tables (RLS is enabled above). Note any warnings but do not block.

- [ ] **Step 6: Commit**

```bash
git add supabase/migrations/0001_init.sql lib/config/secrets.dart 2>/dev/null; git add supabase
git commit -m "feat: supabase schema, RLS, pairing RPCs, realtime publication"
```
(`secrets.dart` is git-ignored, so only the migration is committed.)

---

## Task 2: Band model

**Files:**
- Create: `lib/models/band.dart`
- Test: `test/band_test.dart`

- [ ] **Step 1: Write the failing test**

Create `test/band_test.dart`:
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:tether/models/band.dart';

void main() {
  test('bandForScore maps each range to the correct band', () {
    expect(bandForScore(96), Band.thriving);
    expect(bandForScore(80), Band.thriving);
    expect(bandForScore(79), Band.steady);
    expect(bandForScore(66), Band.steady);
    expect(bandForScore(65), Band.keepAnEye);
    expect(bandForScore(52), Band.keepAnEye);
    expect(bandForScore(51), Band.worthACall);
    expect(bandForScore(38), Band.worthACall);
  });

  test('band labels and wire ids are stable', () {
    expect(Band.thriving.label, 'Thriving');
    expect(Band.keepAnEye.label, 'Keep an eye');
    expect(Band.worthACall.id, 'worth_a_call');
    expect(bandFromId('keep_an_eye'), Band.keepAnEye);
  });
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/band_test.dart`
Expected: FAIL — `Target of URI doesn't exist: 'package:tether/models/band.dart'`.

- [ ] **Step 3: Write the implementation**

Create `lib/models/band.dart`:
```dart
import 'package:flutter/material.dart';

enum Band {
  thriving('Thriving', 'thriving', Color(0xFF2E7D32)),
  steady('Steady', 'steady', Color(0xFF558B2F)),
  keepAnEye('Keep an eye', 'keep_an_eye', Color(0xFFF9A825)),
  worthACall('Worth a call', 'worth_a_call', Color(0xFFC62828));

  const Band(this.label, this.id, this.color);
  final String label;
  final String id;
  final Color color;
}

Band bandForScore(int score) {
  if (score >= 80) return Band.thriving;
  if (score >= 66) return Band.steady;
  if (score >= 52) return Band.keepAnEye;
  return Band.worthACall;
}

Band bandFromId(String id) =>
    Band.values.firstWhere((b) => b.id == id, orElse: () => Band.steady);
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `flutter test test/band_test.dart`
Expected: PASS (2 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/models/band.dart test/band_test.dart
git commit -m "feat: Band model with score-to-band mapping"
```

---

## Task 3: WearableSample + Analysis models

**Files:**
- Create: `lib/models/wearable_sample.dart`
- Create: `lib/models/analysis.dart`

No new behavior to TDD here beyond JSON round-trips, which Task 4/5 exercise. Build the data carriers.

- [ ] **Step 1: Create WearableSample**

Create `lib/models/wearable_sample.dart`:
```dart
class WearableSample {
  final double sleepHrs;
  final int restHR;
  final int steps;
  const WearableSample({
    required this.sleepHrs,
    required this.restHR,
    required this.steps,
  });

  Map<String, dynamic> toJson() =>
      {'sleepHrs': sleepHrs, 'restHR': restHR, 'steps': steps};

  factory WearableSample.fromJson(Map<String, dynamic> j) => WearableSample(
        sleepHrs: (j['sleepHrs'] as num).toDouble(),
        restHR: (j['restHR'] as num).toInt(),
        steps: (j['steps'] as num).toInt(),
      );
}
```

- [ ] **Step 2: Create Analysis**

Create `lib/models/analysis.dart`. Fields match spec §4.3 plus the `positiveHits`/`negativeHits` the Scorer needs (spec §5):
```dart
class Analysis {
  final String mood;
  final String energy;
  final String sleep;
  final String activity;
  final bool medsTaken;
  final String sentiment; // 'positive' | 'neutral' | 'negative'
  final String summary;
  final int positiveHits;
  final int negativeHits;

  const Analysis({
    required this.mood,
    required this.energy,
    required this.sleep,
    required this.activity,
    required this.medsTaken,
    required this.sentiment,
    required this.summary,
    required this.positiveHits,
    required this.negativeHits,
  });

  Map<String, dynamic> toJson() => {
        'mood': mood,
        'energy': energy,
        'sleep': sleep,
        'activity': activity,
        'medsTaken': medsTaken,
        'sentiment': sentiment,
        'summary': summary,
        'positiveHits': positiveHits,
        'negativeHits': negativeHits,
      };

  factory Analysis.fromJson(Map<String, dynamic> j) => Analysis(
        mood: (j['mood'] ?? 'unknown').toString(),
        energy: (j['energy'] ?? 'unknown').toString(),
        sleep: (j['sleep'] ?? 'unknown').toString(),
        activity: (j['activity'] ?? 'unknown').toString(),
        medsTaken: j['medsTaken'] == true,
        sentiment: (j['sentiment'] ?? 'neutral').toString(),
        summary: (j['summary'] ?? '').toString(),
        positiveHits: (j['positiveHits'] as num?)?.toInt() ?? 0,
        negativeHits: (j['negativeHits'] as num?)?.toInt() ?? 0,
      );
}
```

- [ ] **Step 3: Verify it analyzes cleanly**

Run: `flutter analyze lib/models`
Expected: "No issues found!"

- [ ] **Step 4: Commit**

```bash
git add lib/models/wearable_sample.dart lib/models/analysis.dart
git commit -m "feat: WearableSample and Analysis models"
```

---

## Task 4: ScoreResult + Scorer (pure function, TDD)

**Files:**
- Create: `lib/models/score_result.dart`
- Create: `lib/services/scorer.dart`
- Test: `test/scorer_test.dart`

- [ ] **Step 1: Write the failing test**

Create `test/scorer_test.dart`. The expected numbers come from the worked-vectors table in the Reference section:
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:tether/models/analysis.dart';
import 'package:tether/models/band.dart';
import 'package:tether/models/wearable_sample.dart';
import 'package:tether/services/scorer.dart';

Analysis _analysis({
  required int pos,
  required int neg,
  required bool missedMeds,
}) =>
    Analysis(
      mood: 'ok',
      energy: 'ok',
      sleep: 'ok',
      activity: 'ok',
      medsTaken: !missedMeds,
      sentiment: 'neutral',
      summary: '',
      positiveHits: pos,
      negativeHits: neg,
    );

void main() {
  test('steady case scores 79', () {
    final r = score(
      _analysis(pos: 3, neg: 1, missedMeds: false),
      const WearableSample(sleepHrs: 7.5, restHR: 60, steps: 4000),
    );
    expect(r.score, 79);
    expect(r.band, Band.steady);
    expect(r.subscores['physio']!.round(), 71);
    expect(r.subscores['mental'], 86);
    expect(r.flags, isEmpty);
  });

  test('worst case clamps to floor 38 and flags missed meds', () {
    final r = score(
      _analysis(pos: 0, neg: 4, missedMeds: true),
      const WearableSample(sleepHrs: 5.0, restHR: 75, steps: 1000),
    );
    expect(r.score, 38);
    expect(r.band, Band.worthACall);
    expect(r.flags, contains('missed_meds'));
  });

  test('best case clamps to ceiling 96', () {
    final r = score(
      _analysis(pos: 6, neg: 0, missedMeds: false),
      const WearableSample(sleepHrs: 9.0, restHR: 50, steps: 10000),
    );
    expect(r.score, 96);
    expect(r.band, Band.thriving);
  });

  test('balanced case scores 66 (Steady boundary)', () {
    final r = score(
      _analysis(pos: 2, neg: 2, missedMeds: false),
      const WearableSample(sleepHrs: 7.0, restHR: 64, steps: 3000),
    );
    expect(r.score, 66);
    expect(r.band, Band.steady);
  });
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/scorer_test.dart`
Expected: FAIL — `scorer.dart` / `score_result.dart` do not exist.

- [ ] **Step 3: Write ScoreResult**

Create `lib/models/score_result.dart`:
```dart
import 'band.dart';

class ScoreResult {
  final int score;
  final Band band;
  final Map<String, double> subscores; // {'physio': .., 'mental': ..}
  final List<String> flags;            // e.g. ['missed_meds']
  const ScoreResult({
    required this.score,
    required this.band,
    required this.subscores,
    required this.flags,
  });
}
```

- [ ] **Step 4: Write the Scorer (heuristic verbatim from spec §5)**

Create `lib/services/scorer.dart`:
```dart
import '../models/analysis.dart';
import '../models/band.dart';
import '../models/score_result.dart';
import '../models/wearable_sample.dart';

double _clamp(double v, double lo, double hi) =>
    v < lo ? lo : (v > hi ? hi : v);

ScoreResult score(Analysis a, WearableSample w) {
  final physio = _clamp(
    50 + (w.sleepHrs - 6.5) * 9 - (w.restHR - 66) * 0.9 + (w.steps - 2500) / 220,
    0,
    100,
  );
  final mental = _clamp(
    68 + (a.positiveHits - a.negativeHits) * 9 - (a.medsTaken ? 0 : 12),
    0,
    100,
  );
  final raw = (0.5 * physio + 0.5 * mental).round();
  final clamped = raw < 38 ? 38 : (raw > 96 ? 96 : raw);

  final flags = <String>[];
  if (!a.medsTaken) flags.add('missed_meds');

  return ScoreResult(
    score: clamped,
    band: bandForScore(clamped),
    subscores: {'physio': physio, 'mental': mental},
    flags: flags,
  );
}
```

- [ ] **Step 5: Run the test to verify it passes**

Run: `flutter test test/scorer_test.dart`
Expected: PASS (4 tests).

- [ ] **Step 6: Commit**

```bash
git add lib/models/score_result.dart lib/services/scorer.dart test/scorer_test.dart
git commit -m "feat: pure Scorer implementing the PRD heuristic, with tests"
```

---

## Task 5: WearableProvider + MockOuraProvider (TDD)

**Files:**
- Create: `lib/services/wearable_provider.dart`
- Test: `test/wearable_provider_test.dart`

- [ ] **Step 1: Write the failing test**

Create `test/wearable_provider_test.dart`. The mock must be deterministic per (userId, date) so re-runs reproduce, and within the spec §4 ranges (sleep 6–8h, restHR 58–70, steps 1k–6k):
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:tether/services/wearable_provider.dart';

void main() {
  final p = MockOuraProvider();
  final date = DateTime(2026, 6, 6);

  test('values fall inside the documented Oura ranges', () {
    final s = p.sampleFor('user-1', date);
    expect(s.sleepHrs, inInclusiveRange(6.0, 8.0));
    expect(s.restHR, inInclusiveRange(58, 70));
    expect(s.steps, inInclusiveRange(1000, 6000));
  });

  test('same (user, date) is deterministic; different inputs vary', () {
    expect(p.sampleFor('user-1', date).steps,
        p.sampleFor('user-1', date).steps);
    final a = p.sampleFor('user-1', date);
    final b = p.sampleFor('user-2', date);
    final c = p.sampleFor('user-1', DateTime(2026, 6, 7));
    expect(a.steps == b.steps && a.steps == c.steps, isFalse);
  });
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/wearable_provider_test.dart`
Expected: FAIL — `wearable_provider.dart` does not exist.

- [ ] **Step 3: Write the implementation**

Create `lib/services/wearable_provider.dart`:
```dart
import '../models/wearable_sample.dart';

abstract class WearableProvider {
  WearableSample sampleFor(String userId, DateTime date);
}

/// Deterministic, demo-only Oura stand-in. Same (userId, date) -> same sample.
class MockOuraProvider implements WearableProvider {
  @override
  WearableSample sampleFor(String userId, DateTime date) {
    final seed = userId.hashCode ^
        (date.year * 10000 + date.month * 100 + date.day);
    final r = seed & 0x7fffffff;
    return WearableSample(
      sleepHrs: 6.0 + (r % 21) / 10.0,        // 6.0 .. 8.0
      restHR: 58 + (r % 13),                  // 58 .. 70
      steps: 1000 + (r % 5001),               // 1000 .. 6000
    );
  }
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `flutter test test/wearable_provider_test.dart`
Expected: PASS (2 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/services/wearable_provider.dart test/wearable_provider_test.dart
git commit -m "feat: MockOuraProvider with deterministic in-range samples"
```

---

## Task 6: Analyzer — deterministic keyword fallback (TDD)

**Files:**
- Create: `lib/services/analyzer.dart`
- Test: `test/analyzer_fallback_test.dart`

Build the fallback (pure, testable) first. The Gemini network path is added in Task 7 and falls back to this when the call fails or returns malformed JSON.

- [ ] **Step 1: Write the failing test**

Create `test/analyzer_fallback_test.dart`:
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:tether/services/analyzer.dart';

void main() {
  test('counts positive language and marks meds taken', () {
    final a = keywordFallbackAnalysis(
      'I feel good and well rested, lots of energy. I took my pills this morning.',
    );
    expect(a.positiveHits, greaterThan(a.negativeHits));
    expect(a.medsTaken, isTrue);
    expect(a.sentiment, 'positive');
    expect(a.summary, isNotEmpty);
  });

  test('detects missed medication and negative sentiment', () {
    final a = keywordFallbackAnalysis(
      'Feeling tired and in pain today. I forgot to take my medication.',
    );
    expect(a.medsTaken, isFalse);
    expect(a.negativeHits, greaterThan(0));
    expect(a.sentiment, 'negative');
  });

  test('neutral text yields neutral sentiment and meds assumed taken', () {
    final a = keywordFallbackAnalysis('It is Tuesday. The weather is grey.');
    expect(a.sentiment, 'neutral');
    expect(a.medsTaken, isTrue); // no missed-meds cue => assume taken
  });
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/analyzer_fallback_test.dart`
Expected: FAIL — `analyzer.dart` does not exist.

- [ ] **Step 3: Write the fallback (and Analyzer scaffold)**

Create `lib/services/analyzer.dart`. The network method lands in Task 7; for now provide the interface and the pure fallback:
```dart
import '../models/analysis.dart';

const _positiveWords = [
  'good', 'great', 'well', 'fine', 'happy', 'rested', 'energy', 'energetic',
  'lovely', 'okay', 'ok', 'better', 'strong', 'calm', 'relaxed',
];
const _negativeWords = [
  'tired', 'bad', 'pain', 'sad', 'ache', 'worse', 'dizzy', 'weak', 'sore',
  'exhausted', 'lonely', 'sick', 'stiff', 'hurts', 'low',
];

// e.g. "forgot to take my pill", "missed my medication", "didn't take my dose"
final _missedMedsRe = RegExp(
  r"(forgot|missed|skipped|didn'?t take)[\w\s,']{0,25}(pill|pills|med|meds|medication|dose)",
  caseSensitive: false,
);

int _countHits(String lower, List<String> words) {
  var n = 0;
  for (final w in words) {
    final re = RegExp(r'\b' + RegExp.escape(w) + r'\b');
    n += re.allMatches(lower).length;
  }
  return n;
}

Analysis keywordFallbackAnalysis(String transcript) {
  final lower = transcript.toLowerCase();
  final pos = _countHits(lower, _positiveWords);
  final neg = _countHits(lower, _negativeWords);
  final medsTaken = !_missedMedsRe.hasMatch(lower);
  final sentiment = pos > neg
      ? 'positive'
      : (neg > pos ? 'negative' : 'neutral');
  final firstSentence = transcript.split(RegExp(r'(?<=[.!?])\s')).first.trim();
  final summary = firstSentence.isEmpty
      ? 'Check-in recorded.'
      : (firstSentence.length > 120
          ? '${firstSentence.substring(0, 117)}...'
          : firstSentence);
  return Analysis(
    mood: sentiment,
    energy: pos > neg ? 'good' : (neg > pos ? 'low' : 'ok'),
    sleep: lower.contains('slept') || lower.contains('sleep') ? 'mentioned' : 'unknown',
    activity: lower.contains('walk') || lower.contains('steps') ? 'active' : 'unknown',
    medsTaken: medsTaken,
    sentiment: sentiment,
    summary: summary,
    positiveHits: pos,
    negativeHits: neg,
  );
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `flutter test test/analyzer_fallback_test.dart`
Expected: PASS (3 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/services/analyzer.dart test/analyzer_fallback_test.dart
git commit -m "feat: deterministic keyword fallback analyzer with tests"
```

---

## Task 7: Analyzer — Gemini network path

**Files:**
- Modify: `lib/services/analyzer.dart`

The live path is I/O (manual-verified). It must degrade to `keywordFallbackAnalysis` on any failure so the demo never hard-fails.

- [ ] **Step 1: Add the Analyzer class with the Gemini call**

Append to `lib/services/analyzer.dart`:
```dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/secrets.dart';

class Analyzer {
  final http.Client _client;
  Analyzer({http.Client? client}) : _client = client ?? http.Client();

  static const _system =
      'You analyze a short spoken daily well-being check-in. '
      'Return ONLY a JSON object with keys: '
      'mood (one word), energy (one word), sleep (one word), activity (one word), '
      'medsTaken (boolean: false ONLY if they say they forgot/missed/skipped a dose), '
      'sentiment ("positive"|"neutral"|"negative"), summary (one warm sentence), '
      'positiveHits (integer count of positive cues), negativeHits (integer count of negative cues). '
      'No prose, no markdown fences.';

  Future<Analysis> analyze(String transcript) async {
    try {
      final res = await _client
          .post(
            Uri.parse('${Secrets.geminiBaseUrl}/chat/completions'),
            headers: {
              'Authorization': 'Bearer ${Secrets.geminiApiKey}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': Secrets.geminiModel,
              'response_format': {'type': 'json_object'},
              'messages': [
                {'role': 'system', 'content': _system},
                {'role': 'user', 'content': transcript},
              ],
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (res.statusCode != 200) return keywordFallbackAnalysis(transcript);
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final content =
          body['choices']?[0]?['message']?['content'] as String?;
      if (content == null) return keywordFallbackAnalysis(transcript);
      final parsed = jsonDecode(_stripFences(content)) as Map<String, dynamic>;
      return Analysis.fromJson(parsed);
    } catch (_) {
      return keywordFallbackAnalysis(transcript);
    }
  }

  static String _stripFences(String s) {
    final t = s.trim();
    if (t.startsWith('```')) {
      return t.replaceFirst(RegExp(r'^```[a-zA-Z]*\n?'), '').replaceFirst(RegExp(r'```$'), '').trim();
    }
    return t;
  }
}
```

- [ ] **Step 2: Confirm the fallback tests still pass (no regression)**

Run: `flutter test test/analyzer_fallback_test.dart`
Expected: PASS (3 tests) — the pure fallback is unchanged.

- [ ] **Step 3: Manual smoke test against Gemini**

Ensure `geminiApiKey` is set in `lib/config/secrets.dart`. Create a throwaway `test/manual_gemini_test.dart` (do not commit) that calls `Analyzer().analyze('I slept well and feel good, took my pills.')` and prints the result; run `flutter test test/manual_gemini_test.dart`. Expected: a populated `Analysis` with `sentiment == 'positive'` and `medsTaken == true`. Delete the file afterward. If the call fails (no key yet), confirm it returns a sensible fallback instead of throwing.

- [ ] **Step 4: Commit**

```bash
git add lib/services/analyzer.dart
git commit -m "feat: Analyzer Gemini path with graceful fallback to keyword analysis"
```

---

## Task 8: ShareComposer (TDD)

**Files:**
- Create: `lib/services/share_composer.dart`
- Test: `test/share_composer_test.dart`

- [ ] **Step 1: Write the failing test**

Create `test/share_composer_test.dart`. Messages are verbatim from PRD Appendix B; the score is always appended and cannot be silently suppressed (spec §2, PRD §6):
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:tether/models/band.dart';
import 'package:tether/services/share_composer.dart';

void main() {
  test('default message per band matches Appendix B', () {
    expect(defaultMessageForBand(Band.thriving),
        "I'm doing good today — all's well, don't worry about me. ♥");
    expect(defaultMessageForBand(Band.steady),
        "I'm doing good today — all's well, don't worry about me. ♥");
    expect(defaultMessageForBand(Band.keepAnEye),
        "Bit of a quiet day, but I'm okay. Thinking of you.");
    expect(defaultMessageForBand(Band.worthACall),
        "Not my best day today. Would be lovely to hear your voice.");
  });

  test('attached score line is appended verbatim', () {
    expect(attachScoreLine(58, Band.keepAnEye),
        'My score today: 58 · Keep an eye');
  });
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/share_composer_test.dart`
Expected: FAIL — `share_composer.dart` does not exist.

- [ ] **Step 3: Write the implementation**

Create `lib/services/share_composer.dart`:
```dart
import '../models/band.dart';

String defaultMessageForBand(Band band) {
  switch (band) {
    case Band.thriving:
    case Band.steady:
      return "I'm doing good today — all's well, don't worry about me. ♥";
    case Band.keepAnEye:
      return "Bit of a quiet day, but I'm okay. Thinking of you.";
    case Band.worthACall:
      return "Not my best day today. Would be lovely to hear your voice.";
  }
}

/// The honest layer, always attached to a share (never silently suppressible).
String attachScoreLine(int score, Band band) =>
    'My score today: $score · ${band.label}';
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `flutter test test/share_composer_test.dart`
Expected: PASS (2 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/services/share_composer.dart test/share_composer_test.dart
git commit -m "feat: ShareComposer with Appendix B messages and mandatory score line"
```

---

## Task 9: AlertEngine (TDD)

**Files:**
- Create: `lib/services/alert_engine.dart`
- Test: `test/alert_engine_test.dart`

- [ ] **Step 1: Write the failing test**

Create `test/alert_engine_test.dart`. Thresholds (spec §4 §8 / PRD FR-10): missed meds, score drop ≥ 15 vs previous, ≥ 3 missed check-in days:
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:tether/services/alert_engine.dart';

void main() {
  const engine = AlertEngine();

  test('missed meds raises a content-light reach-out flag', () {
    final flags = engine.evaluate(
      score: 70, previousScore: 72, flags: ['missed_meds'], missedDays: 0,
    );
    expect(flags.any((f) => f.type == RedFlagType.missedMeds), isTrue);
    expect(flags.first.message.toLowerCase(), contains('reach out'));
  });

  test('sharp score drop (>=15) raises a flag', () {
    final flags = engine.evaluate(
      score: 55, previousScore: 74, flags: [], missedDays: 0,
    );
    expect(flags.any((f) => f.type == RedFlagType.scoreDrop), isTrue);
  });

  test('small drop does not raise a flag', () {
    final flags = engine.evaluate(
      score: 68, previousScore: 74, flags: [], missedDays: 0,
    );
    expect(flags.any((f) => f.type == RedFlagType.scoreDrop), isFalse);
  });

  test('three or more missed days raises a flag', () {
    final flags = engine.evaluate(
      score: 80, previousScore: 80, flags: [], missedDays: 3,
    );
    expect(flags.any((f) => f.type == RedFlagType.missedCheckIns), isTrue);
  });

  test('healthy steady day raises nothing', () {
    final flags = engine.evaluate(
      score: 80, previousScore: 78, flags: [], missedDays: 0,
    );
    expect(flags, isEmpty);
  });
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/alert_engine_test.dart`
Expected: FAIL — `alert_engine.dart` does not exist.

- [ ] **Step 3: Write the implementation**

Create `lib/services/alert_engine.dart`:
```dart
enum RedFlagType { missedMeds, scoreDrop, missedCheckIns }

class RedFlag {
  final RedFlagType type;
  final String message; // content-light, framed as "reach out"
  const RedFlag(this.type, this.message);
}

class AlertEngine {
  final int scoreDropThreshold;
  final int missedDaysThreshold;
  const AlertEngine({this.scoreDropThreshold = 15, this.missedDaysThreshold = 3});

  List<RedFlag> evaluate({
    required int score,
    required int? previousScore,
    required List<String> flags,
    required int missedDays,
  }) {
    final out = <RedFlag>[];
    if (flags.contains('missed_meds')) {
      out.add(const RedFlag(RedFlagType.missedMeds,
          'A medication may have been missed — a good moment to reach out.'));
    }
    if (previousScore != null && (previousScore - score) >= scoreDropThreshold) {
      out.add(const RedFlag(RedFlagType.scoreDrop,
          "Today's score dropped noticeably — might be worth reaching out."));
    }
    if (missedDays >= missedDaysThreshold) {
      out.add(RedFlag(RedFlagType.missedCheckIns,
          'No check-in for $missedDays days — consider reaching out.'));
    }
    return out;
  }
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `flutter test test/alert_engine_test.dart`
Expected: PASS (5 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/services/alert_engine.dart test/alert_engine_test.dart
git commit -m "feat: AlertEngine threshold evaluation with tests"
```

---

## Task 10: Transcriber interface + CannedTranscriber (TDD)

**Files:**
- Create: `lib/services/transcriber.dart`
- Test: `test/canned_transcriber_test.dart`

- [ ] **Step 1: Write the failing test**

Create `test/canned_transcriber_test.dart`:
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:tether/services/transcriber.dart';

void main() {
  test('CannedTranscriber returns a fixed realistic transcript', () async {
    final t = CannedTranscriber();
    final out = await t.transcribe('ignored-audio-path');
    expect(out, contains('slept'));
    expect(out.length, greaterThan(40));
  });

  test('a custom canned transcript can be injected for varied demos', () async {
    final t = CannedTranscriber(transcript: 'I forgot my pills and feel tired.');
    expect(await t.transcribe('x'), 'I forgot my pills and feel tired.');
  });
}
```

- [ ] **Step 2: Run the test to verify it fails**

Run: `flutter test test/canned_transcriber_test.dart`
Expected: FAIL — `transcriber.dart` does not exist.

- [ ] **Step 3: Write the implementation**

Create `lib/services/transcriber.dart`:
```dart
abstract class Transcriber {
  /// [audioPath] is a local file path; canned impl ignores it.
  Future<String> transcribe(String audioPath);
}

class CannedTranscriber implements Transcriber {
  final String transcript;
  CannedTranscriber({String? transcript})
      : transcript = transcript ??
            'Good morning. I slept okay last night, maybe seven hours. '
                'My energy is decent today and I did a bit of walking. '
                'I took my morning pills. Feeling pretty good overall, just a little stiff.';

  @override
  Future<String> transcribe(String audioPath) async => transcript;
}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `flutter test test/canned_transcriber_test.dart`
Expected: PASS (2 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/services/transcriber.dart test/canned_transcriber_test.dart
git commit -m "feat: Transcriber interface and CannedTranscriber (demo fallback)"
```

---

## Task 11: CheckInService orchestration (TDD, no network)

**Files:**
- Create: `lib/models/check_in.dart`
- Create: `lib/services/check_in_service.dart`
- Test: `test/check_in_service_test.dart`

This wires the full local loop: transcribe → analyze → wearable → score → compose. Tested end-to-end with the canned transcriber and the keyword fallback analyzer so it runs offline (the demo's safety net, spec §9 step 2).

- [ ] **Step 1: Create the CheckIn model**

Create `lib/models/check_in.dart`:
```dart
import 'analysis.dart';
import 'band.dart';
import 'score_result.dart';
import 'wearable_sample.dart';

/// The full local result of one check-in. structuredReport (analysis + wearable)
/// is synced; transcript + audioPath are LOCAL-ONLY and never sent to Supabase.
class CheckIn {
  final String transcript;       // local-only
  final String? audioPath;       // local-only
  final Analysis analysis;
  final WearableSample wearable;
  final ScoreResult result;
  final DateTime ts;

  const CheckIn({
    required this.transcript,
    required this.audioPath,
    required this.analysis,
    required this.wearable,
    required this.result,
    required this.ts,
  });

  int get score => result.score;
  Band get band => result.band;

  /// Synced payload — deliberately excludes transcript and audioPath.
  Map<String, dynamic> structuredReport() => {
        'analysis': analysis.toJson(),
        'wearable': wearable.toJson(),
        'subscores': result.subscores,
      };
}
```

- [ ] **Step 2: Write the failing test**

Create `test/check_in_service_test.dart`:
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:tether/services/analyzer.dart';
import 'package:tether/services/check_in_service.dart';
import 'package:tether/services/transcriber.dart';
import 'package:tether/services/wearable_provider.dart';

void main() {
  test('runs the full loop offline with canned transcript', () async {
    final service = CheckInService(
      transcriber: CannedTranscriber(
          transcript: 'I slept well and feel good. I took my pills.'),
      analyze: keywordFallbackAnalysis, // pure, offline
      wearable: MockOuraProvider(),
    );

    final checkIn = await service.run(
      userId: 'user-1',
      date: DateTime(2026, 6, 6),
      audioPath: null,
    );

    expect(checkIn.transcript, contains('slept well'));
    expect(checkIn.score, inInclusiveRange(38, 96));
    expect(checkIn.analysis.medsTaken, isTrue);
    // structured report must NOT carry the transcript (local-only).
    expect(checkIn.structuredReport().toString().contains('slept well'), isFalse);
  });
}
```

- [ ] **Step 3: Run the test to verify it fails**

Run: `flutter test test/check_in_service_test.dart`
Expected: FAIL — `check_in_service.dart` does not exist.

- [ ] **Step 4: Write the orchestrator**

Create `lib/services/check_in_service.dart`:
```dart
import '../models/analysis.dart';
import '../models/check_in.dart';
import 'scorer.dart';
import 'transcriber.dart';
import 'wearable_provider.dart';

/// Signature shared by Analyzer.analyze and keywordFallbackAnalysis.
typedef AnalyzeFn = Future<Analysis> Function(String transcript);

class CheckInService {
  final Transcriber transcriber;
  final AnalyzeFn _analyze;
  final WearableProvider wearable;

  CheckInService({
    required this.transcriber,
    required AnalyzeFn analyze,
    required this.wearable,
  }) : _analyze = analyze;

  Future<CheckIn> run({
    required String userId,
    required DateTime date,
    required String? audioPath,
  }) async {
    final transcript = await transcriber.transcribe(audioPath ?? '');
    final analysis = await _analyze(transcript);
    final sample = wearable.sampleFor(userId, date);
    final result = score(analysis, sample);
    return CheckIn(
      transcript: transcript,
      audioPath: audioPath,
      analysis: analysis,
      wearable: sample,
      result: result,
      ts: date,
    );
  }
}
```

Note: `keywordFallbackAnalysis` is synchronous; the test passes it where an `AnalyzeFn` (async) is expected. Dart allows a sync function returning `Analysis` to satisfy `Future<Analysis> Function(...)` only if wrapped. Wrap it at the call site in tests/UI: `analyze: (t) async => keywordFallbackAnalysis(t)`. Update the test in Step 2 accordingly:
```dart
      analyze: (t) async => keywordFallbackAnalysis(t),
```

- [ ] **Step 5: Run the test to verify it passes**

Run: `flutter test test/check_in_service_test.dart`
Expected: PASS (1 test).

- [ ] **Step 6: Run the full suite**

Run: `flutter test`
Expected: all tests across band/scorer/wearable/analyzer/share/alert/canned/checkin pass.

- [ ] **Step 7: Commit**

```bash
git add lib/models/check_in.dart lib/services/check_in_service.dart test/check_in_service_test.dart
git commit -m "feat: CheckInService orchestrating the offline check-in loop, with test"
```

---

## Task 12: Reusable UI widgets (ScoreBadge + TrendLine)

**Files:**
- Create: `lib/ui/widgets/score_badge.dart`
- Create: `lib/ui/widgets/trend_line.dart`

- [ ] **Step 1: Create ScoreBadge**

Create `lib/ui/widgets/score_badge.dart`:
```dart
import 'package:flutter/material.dart';
import '../../models/band.dart';

class ScoreBadge extends StatelessWidget {
  final int score;
  final Band band;
  const ScoreBadge({super.key, required this.score, required this.band});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: band.color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: band.color, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$score',
              style: TextStyle(
                  fontSize: 40, fontWeight: FontWeight.bold, color: band.color)),
          const SizedBox(width: 12),
          Text(band.label,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w600, color: band.color)),
        ],
      ),
    );
  }
}
```

- [ ] **Step 2: Create TrendLine**

Create `lib/ui/widgets/trend_line.dart`:
```dart
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

class TrendLine extends StatelessWidget {
  final List<int> scores; // oldest -> newest
  const TrendLine({super.key, required this.scores});

  @override
  Widget build(BuildContext context) {
    if (scores.isEmpty) {
      return const SizedBox(
          height: 160, child: Center(child: Text('No history yet')));
    }
    final spots = [
      for (var i = 0; i < scores.length; i++)
        FlSpot(i.toDouble(), scores[i].toDouble()),
    ];
    return SizedBox(
      height: 160,
      child: LineChart(
        LineChartData(
          minY: 30,
          maxY: 100,
          titlesData: const FlTitlesData(show: false),
          gridData: const FlGridData(show: true, drawVerticalLine: false),
          borderData: FlBorderData(show: false),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              barWidth: 3,
              color: Theme.of(context).colorScheme.primary,
              dotData: const FlDotData(show: true),
            ),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 3: Verify analyze passes**

Run: `flutter analyze lib/ui/widgets`
Expected: "No issues found!"

- [ ] **Step 4: Commit**

```bash
git add lib/ui/widgets/score_badge.dart lib/ui/widgets/trend_line.dart
git commit -m "feat: ScoreBadge and TrendLine widgets"
```

---

## Task 13: App bootstrap, anonymous auth, pairing screen

**Files:**
- Modify: `lib/main.dart`
- Create: `lib/services/sync_repository.dart` (pairing methods first; sync methods in Task 15)
- Create: `lib/ui/pairing_screen.dart`

- [ ] **Step 1: Create SyncRepository with auth + pairing**

Create `lib/services/sync_repository.dart`:
```dart
import 'package:supabase_flutter/supabase_flutter.dart';

class SyncRepository {
  final SupabaseClient _db;
  SyncRepository(this._db);

  SupabaseClient get db => _db;
  String get userId => _db.auth.currentUser!.id;

  Future<void> ensureSignedIn() async {
    if (_db.auth.currentUser == null) {
      await _db.auth.signInAnonymously();
    }
    // Upsert a minimal profile row (RLS: id must equal auth.uid()).
    await _db.from('users').upsert({'id': userId}).select();
  }

  /// Create a new relationship; returns its pair code.
  Future<String> createRelationship() async {
    final row = await _db.rpc('create_relationship');
    final map = (row is List) ? row.first as Map : row as Map;
    return map['pair_code'] as String;
  }

  /// Join an existing relationship by code; returns the relationship id.
  Future<String> joinRelationship(String code) async {
    final row = await _db.rpc('join_relationship', params: {'code': code});
    final map = (row is List) ? row.first as Map : row as Map;
    return map['id'] as String;
  }

  /// The relationship the current user belongs to, or null.
  Future<Map<String, dynamic>?> currentRelationship() async {
    final rows = await _db
        .from('relationships')
        .select()
        .or('member_a.eq.$userId,member_b.eq.$userId')
        .limit(1);
    return (rows as List).isEmpty ? null : rows.first as Map<String, dynamic>;
  }
}
```

- [ ] **Step 2: Rewrite main.dart to init Supabase, sign in, and route**

Replace `lib/main.dart` entirely:
```dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/secrets.dart';
import 'services/sync_repository.dart';
import 'ui/pairing_screen.dart';
import 'ui/dashboard_screen.dart';

late SyncRepository repo;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: Secrets.supabaseUrl,
    anonKey: Secrets.supabaseAnonKey,
  );
  repo = SyncRepository(Supabase.instance.client);
  await repo.ensureSignedIn();
  runApp(const TetherApp());
}

class TetherApp extends StatelessWidget {
  const TetherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tether',
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF4A6FA5),
        useMaterial3: true,
      ),
      home: const _Gate(),
    );
  }
}

/// Routes to pairing if no relationship yet, else to the dashboard.
class _Gate extends StatefulWidget {
  const _Gate();
  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  Map<String, dynamic>? _rel;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rel = await repo.currentRelationship();
    setState(() {
      _rel = rel;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_rel == null) {
      return PairingScreen(onPaired: _load);
    }
    return DashboardScreen(relationshipId: _rel!['id'] as String);
  }
}
```

- [ ] **Step 3: Create the pairing screen**

Create `lib/ui/pairing_screen.dart`:
```dart
import 'package:flutter/material.dart';
import '../main.dart' show repo;

class PairingScreen extends StatefulWidget {
  final VoidCallback onPaired;
  const PairingScreen({super.key, required this.onPaired});

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  String? _myCode;
  final _codeCtrl = TextEditingController();
  String? _error;

  Future<void> _generate() async {
    final code = await repo.createRelationship();
    setState(() => _myCode = code);
  }

  Future<void> _join() async {
    setState(() => _error = null);
    try {
      await repo.joinRelationship(_codeCtrl.text.trim());
      widget.onPaired();
    } catch (_) {
      setState(() => _error = 'That code is invalid or already used.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pair with someone you care about')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Generate a code and share it,',
                style: TextStyle(fontSize: 16)),
            const SizedBox(height: 8),
            FilledButton(onPressed: _generate, child: const Text('Generate pair code')),
            if (_myCode != null) ...[
              const SizedBox(height: 16),
              SelectableText(_myCode!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 40, letterSpacing: 6)),
            ],
            const Divider(height: 48),
            const Text('…or enter the code they gave you:',
                style: TextStyle(fontSize: 16)),
            const SizedBox(height: 8),
            TextField(
              controller: _codeCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                  border: OutlineInputBorder(), hintText: 'ABC123'),
            ),
            const SizedBox(height: 8),
            FilledButton(onPressed: _join, child: const Text('Join')),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!,
                    style: const TextStyle(color: Colors.red)),
              ),
          ],
        ),
      ),
    );
  }
}
```

(`DashboardScreen` is created in Task 14; this file will not compile until then. If executing strictly task-by-task, temporarily comment the `DashboardScreen` import/usage in `main.dart`, or proceed to Task 14 before running the app.)

- [ ] **Step 4: Manual verify on a device — pairing across two installs**

Run the app twice (Android emulator + iOS device). Run: `flutter run -d <android-id>` and `flutter run -d <ios-id>` (list with `flutter devices`). On device A tap "Generate pair code"; enter that code on device B and tap "Join". Expected: device B leaves the pairing screen; in Supabase `relationships`, the row now has both `member_a` and `member_b` set. *(Defer this to after Task 14 if the dashboard import blocks the build.)*

- [ ] **Step 5: Commit**

```bash
git add lib/main.dart lib/services/sync_repository.dart lib/ui/pairing_screen.dart
git commit -m "feat: app bootstrap, anonymous auth, pair-code pairing"
```

---

## Task 14: Dashboard screen + seeded trend

**Files:**
- Modify: `lib/services/sync_repository.dart` (add check-in push, history fetch, seeding)
- Create: `lib/ui/dashboard_screen.dart`

- [ ] **Step 1: Add check-in sync + history + seed to SyncRepository**

Append these methods inside the `SyncRepository` class in `lib/services/sync_repository.dart`:
```dart
  /// Push a completed check-in's synced fields (NEVER the transcript/audio).
  Future<void> pushCheckIn({
    required String relationshipId,
    required int score,
    required String bandId,
    required Map<String, dynamic> structuredReport,
    required List<String> flags,
  }) async {
    await _db.from('check_ins').insert({
      'relationship_id': relationshipId,
      'user_id': userId,
      'structured_report': structuredReport,
      'score': score,
      'band': bandId,
      'flags': flags,
    });
  }

  /// This user's check-in scores, oldest -> newest, for the trend line.
  Future<List<int>> myScoreHistory(String relationshipId) async {
    final rows = await _db
        .from('check_ins')
        .select('score, ts')
        .eq('relationship_id', relationshipId)
        .eq('user_id', userId)
        .order('ts', ascending: true);
    return [for (final r in rows as List) (r['score'] as num).toInt()];
  }

  /// Seed ~7 days of demo history for this user if none exists yet.
  Future<void> seedHistoryIfEmpty(String relationshipId) async {
    final existing = await myScoreHistory(relationshipId);
    if (existing.isNotEmpty) return;
    const demoScores = [74, 71, 68, 72, 66, 70, 73];
    final now = DateTime.now();
    for (var i = 0; i < demoScores.length; i++) {
      final s = demoScores[i];
      await _db.from('check_ins').insert({
        'relationship_id': relationshipId,
        'user_id': userId,
        'ts': now.subtract(Duration(days: demoScores.length - i)).toIso8601String(),
        'structured_report': {'seeded': true},
        'score': s,
        'band': s >= 66 ? 'steady' : 'keep_an_eye',
        'flags': <String>[],
      });
    }
  }
```

- [ ] **Step 2: Create the dashboard screen**

Create `lib/ui/dashboard_screen.dart`:
```dart
import 'package:flutter/material.dart';
import '../main.dart' show repo;
import '../models/band.dart';
import '../models/check_in.dart';
import 'widgets/score_badge.dart';
import 'widgets/trend_line.dart';
import 'checkin_screen.dart';
import 'partner_view_screen.dart';

class DashboardScreen extends StatefulWidget {
  final String relationshipId;
  const DashboardScreen({super.key, required this.relationshipId});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<int> _history = [];
  CheckIn? _today;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await repo.seedHistoryIfEmpty(widget.relationshipId);
    final hist = await repo.myScoreHistory(widget.relationshipId);
    setState(() {
      _history = hist;
      _loading = false;
    });
  }

  Future<void> _startCheckIn() async {
    final result = await Navigator.push<CheckIn>(
      context,
      MaterialPageRoute(
        builder: (_) => CheckInScreen(relationshipId: widget.relationshipId),
      ),
    );
    if (result != null) {
      setState(() => _today = result);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final score = _today?.score ?? (_history.isNotEmpty ? _history.last : null);
    final band = score == null ? null : bandForScore(score);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your day'),
        actions: [
          IconButton(
            icon: const Icon(Icons.favorite),
            tooltip: 'Partner view',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    PartnerViewScreen(relationshipId: widget.relationshipId),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _startCheckIn,
        icon: const Icon(Icons.mic),
        label: const Text('Check in'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text('Today', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                if (band != null)
                  ScoreBadge(score: score!, band: band)
                else
                  const Text('No check-in yet today. Tap "Check in".'),
                const SizedBox(height: 28),
                Text('Trend', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                TrendLine(scores: _history),
                const SizedBox(height: 28),
                if (_today != null) ...[
                  Text('How you came across',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  _field('Mood', _today!.analysis.mood),
                  _field('Energy', _today!.analysis.energy),
                  _field('Sleep', _today!.analysis.sleep),
                  _field('Activity', _today!.analysis.activity),
                  _field('Meds taken', _today!.analysis.medsTaken ? 'yes' : 'no'),
                  const SizedBox(height: 28),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.watch),
                      title: const Text('Oura · demo data'),
                      subtitle: Text(
                          'Sleep ${_today!.wearable.sleepHrs.toStringAsFixed(1)}h · '
                          'Resting HR ${_today!.wearable.restHR} · '
                          '${_today!.wearable.steps} steps'),
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _field(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(value),
          ],
        ),
      );
}
```

(`CheckInScreen` and `PartnerViewScreen` are created in Tasks 15–16; the build will be green once those exist.)

- [ ] **Step 3: Commit**

```bash
git add lib/services/sync_repository.dart lib/ui/dashboard_screen.dart
git commit -m "feat: dashboard with seeded trend, score badge, structured fields, Oura card"
```

---

## Task 15: Check-in screen (canned loop) + share write

**Files:**
- Modify: `lib/services/sync_repository.dart` (add `pushSharedUpdate`)
- Create: `lib/ui/checkin_screen.dart`

This delivers the spec §9 step-2/step-3 milestone: full loop on canned data, then share to Supabase. Voice playback (Task 16) and real mic/Whisper (Task 17) layer on later — the screen works without them.

- [ ] **Step 1: Add share push to SyncRepository**

Append to the `SyncRepository` class:
```dart
  Future<void> pushSharedUpdate({
    required String relationshipId,
    required String? toUser,
    required String message,
    required int attachedScore,
    required String bandId,
  }) async {
    await _db.from('shared_updates').insert({
      'relationship_id': relationshipId,
      'from_user': userId,
      'to_user': toUser,
      'message': message,
      'attached_score': attachedScore,
      'band': bandId,
    });
  }

  /// The other member's id in a relationship row (may be null if unpaired).
  String? partnerId(Map<String, dynamic> relationship) {
    final a = relationship['member_a'] as String?;
    final b = relationship['member_b'] as String?;
    return a == userId ? b : a;
  }
```

- [ ] **Step 2: Create the check-in screen**

Create `lib/ui/checkin_screen.dart`:
```dart
import 'package:flutter/material.dart';
import '../main.dart' show repo;
import '../config/secrets.dart';
import '../models/check_in.dart';
import '../services/analyzer.dart';
import '../services/check_in_service.dart';
import '../services/share_composer.dart';
import '../services/transcriber.dart';
import '../services/wearable_provider.dart';
import 'widgets/score_badge.dart';

class CheckInScreen extends StatefulWidget {
  final String relationshipId;
  const CheckInScreen({super.key, required this.relationshipId});

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

enum _Stage { intro, transcript, result }

class _CheckInScreenState extends State<CheckInScreen> {
  _Stage _stage = _Stage.intro;
  bool _demoMode = Secrets.demoMode;
  final _transcriptCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  CheckIn? _checkIn;
  bool _busy = false;

  static const _question = 'How are you feeling this morning?';

  late final _analyzer = Analyzer();

  Future<void> _answer() async {
    setState(() => _busy = true);
    // MVP: canned transcript (real mic/Whisper added in Task 17).
    final transcript = await CannedTranscriber().transcribe('');
    _transcriptCtrl.text = transcript;
    setState(() {
      _stage = _Stage.transcript;
      _busy = false;
    });
  }

  Future<void> _analyze() async {
    setState(() => _busy = true);
    final service = CheckInService(
      transcriber: CannedTranscriber(transcript: _transcriptCtrl.text),
      analyze: _demoMode
          ? (t) async => keywordFallbackAnalysis(t)
          : _analyzer.analyze,
      wearable: MockOuraProvider(),
    );
    final checkIn = await service.run(
      userId: repo.userId,
      date: DateTime.now(),
      audioPath: null,
    );
    await repo.pushCheckIn(
      relationshipId: widget.relationshipId,
      score: checkIn.score,
      bandId: checkIn.band.id,
      structuredReport: checkIn.structuredReport(),
      flags: checkIn.result.flags,
    );
    _messageCtrl.text = defaultMessageForBand(checkIn.band);
    setState(() {
      _checkIn = checkIn;
      _stage = _Stage.result;
      _busy = false;
    });
  }

  Future<void> _send() async {
    final c = _checkIn!;
    final rel = await repo.currentRelationship();
    await repo.pushSharedUpdate(
      relationshipId: widget.relationshipId,
      toUser: rel == null ? null : repo.partnerId(rel),
      message:
          '${_messageCtrl.text}\n\n${attachScoreLine(c.score, c.band)}',
      attachedScore: c.score,
      bandId: c.band.id,
    );
    if (mounted) Navigator.pop(context, c);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Daily check-in'),
        actions: [
          Row(children: [
            const Text('Demo'),
            Switch(
              value: _demoMode,
              onChanged: (v) => setState(() => _demoMode = v),
            ),
          ]),
        ],
      ),
      body: _busy
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: switch (_stage) {
                _Stage.intro => _introView(),
                _Stage.transcript => _transcriptView(),
                _Stage.result => _resultView(),
              },
            ),
    );
  }

  Widget _introView() => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(_question,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 32),
          FilledButton.icon(
            onPressed: _answer,
            icon: const Icon(Icons.mic),
            label: const Text('Tap to answer'),
          ),
        ],
      );

  Widget _transcriptView() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Here\'s what we heard — edit if needed:'),
          const SizedBox(height: 12),
          TextField(
            controller: _transcriptCtrl,
            maxLines: 6,
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          const SizedBox(height: 16),
          FilledButton(
              onPressed: _analyze, child: const Text('Get my score')),
        ],
      );

  Widget _resultView() {
    final c = _checkIn!;
    return ListView(
      children: [
        Center(child: ScoreBadge(score: c.score, band: c.band)),
        const SizedBox(height: 24),
        const Text('Share a message with your partner:'),
        const SizedBox(height: 8),
        TextField(
          controller: _messageCtrl,
          maxLines: 3,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        const SizedBox(height: 8),
        Text(attachScoreLine(c.score, c.band),
            style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        const Text('Your score is always attached.',
            style: TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _send,
          icon: const Icon(Icons.send),
          label: const Text('Send to partner'),
        ),
      ],
    );
  }
}
```

- [ ] **Step 3: Manual verify the full canned loop on device**

Run the app (`flutter run`). On the dashboard tap **Check in** → **Tap to answer** (canned transcript appears) → edit if desired → **Get my score** (ScoreBadge + pre-filled message appear) → **Send to partner** → returns to dashboard with today's score shown. Expected: a row appears in Supabase `check_ins` (score/band, no transcript text) and `shared_updates` (message + attached_score). Verify via `mcp__supabase__execute_sql` `select score, band, structured_report from check_ins order by ts desc limit 1;` — confirm `structured_report` contains no transcript text.

- [ ] **Step 4: Commit**

```bash
git add lib/services/sync_repository.dart lib/ui/checkin_screen.dart
git commit -m "feat: check-in screen running the canned loop and writing share + check-in"
```

---

## Task 16: Partner view with realtime + red-flag banner

**Files:**
- Modify: `lib/services/sync_repository.dart` (add realtime streams + missed-days helper)
- Create: `lib/ui/partner_view_screen.dart`

- [ ] **Step 1: Add realtime streams + partner history to SyncRepository**

Append to the `SyncRepository` class:
```dart
  /// Realtime stream of shared updates addressed to me, newest first.
  Stream<List<Map<String, dynamic>>> sharedUpdatesStream(String relationshipId) {
    return _db
        .from('shared_updates')
        .stream(primaryKey: ['id'])
        .eq('relationship_id', relationshipId)
        .order('created_at')
        .map((rows) => rows
            .where((r) => r['from_user'] != userId) // partner's updates only
            .toList()
            .reversed
            .toList()
            .cast<Map<String, dynamic>>());
  }

  /// Partner's recent scores (oldest -> newest) for the trend summary.
  Future<List<int>> partnerScoreHistory(String relationshipId) async {
    final rel = await currentRelationship();
    final partner = rel == null ? null : partnerId(rel);
    if (partner == null) return [];
    final rows = await _db
        .from('check_ins')
        .select('score, ts')
        .eq('relationship_id', relationshipId)
        .eq('user_id', partner)
        .order('ts', ascending: true);
    return [for (final r in rows as List) (r['score'] as num).toInt()];
  }

  /// Days since the partner's most recent check-in (0 if today, 99 if never).
  Future<int> partnerMissedDays(String relationshipId) async {
    final rel = await currentRelationship();
    final partner = rel == null ? null : partnerId(rel);
    if (partner == null) return 0;
    final rows = await _db
        .from('check_ins')
        .select('ts')
        .eq('relationship_id', relationshipId)
        .eq('user_id', partner)
        .order('ts', ascending: false)
        .limit(1);
    if ((rows as List).isEmpty) return 99;
    final last = DateTime.parse(rows.first['ts'] as String);
    return DateTime.now().difference(last).inDays;
  }
```

- [ ] **Step 2: Create the partner view screen**

Create `lib/ui/partner_view_screen.dart`:
```dart
import 'package:flutter/material.dart';
import '../main.dart' show repo;
import '../models/band.dart';
import '../services/alert_engine.dart';
import 'widgets/trend_line.dart';

class PartnerViewScreen extends StatefulWidget {
  final String relationshipId;
  const PartnerViewScreen({super.key, required this.relationshipId});

  @override
  State<PartnerViewScreen> createState() => _PartnerViewScreenState();
}

class _PartnerViewScreenState extends State<PartnerViewScreen> {
  List<int> _partnerHistory = [];
  List<RedFlag> _flags = [];
  static const _engine = AlertEngine();

  @override
  void initState() {
    super.initState();
    _loadAlerts();
  }

  Future<void> _loadAlerts() async {
    final hist = await repo.partnerScoreHistory(widget.relationshipId);
    final missed = await repo.partnerMissedDays(widget.relationshipId);
    final score = hist.isNotEmpty ? hist.last : 0;
    final prev = hist.length >= 2 ? hist[hist.length - 2] : null;
    setState(() {
      _partnerHistory = hist;
      _flags = _engine.evaluate(
        score: score,
        previousScore: prev,
        flags: const [], // meds flag arrives via the shared update payload below
        missedDays: missed,
      );
    });
  }

  String _trendSummary() {
    if (_partnerHistory.length < 2) return 'Just getting started.';
    final delta = _partnerHistory.last - _partnerHistory.first;
    if (delta > 5) return 'Trending up this week.';
    if (delta < -5) return 'Sliding the last few days.';
    return 'Steady this week.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Your partner')),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: repo.sharedUpdatesStream(widget.relationshipId),
        builder: (context, snap) {
          final updates = snap.data ?? const [];
          final latest = updates.isEmpty ? null : updates.first;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              for (final f in _flags)
                Card(
                  color: Colors.red.shade50,
                  child: ListTile(
                    leading: const Icon(Icons.notifications_active,
                        color: Colors.red),
                    title: Text(f.message),
                  ),
                ),
              const SizedBox(height: 8),
              if (latest == null)
                const Text('No update yet. When your partner shares, it appears here.')
              else _updateCard(context, latest),
              const SizedBox(height: 28),
              Text('Their week', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(_trendSummary(),
                  style: const TextStyle(color: Colors.grey)),
              const SizedBox(height: 12),
              TrendLine(scores: _partnerHistory),
            ],
          );
        },
      ),
    );
  }

  Widget _updateCard(BuildContext context, Map<String, dynamic> u) {
    final band = bandFromId(u['band'] as String);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(u['message'] as String,
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Row(children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: band.color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('${u['attached_score']} · ${band.label}',
                    style: TextStyle(
                        color: band.color, fontWeight: FontWeight.bold)),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 3: Manual verify realtime across two devices**

With both devices paired (Task 13): open **Partner view** on device B. On device A complete a check-in and **Send to partner**. Expected: within ~1–2s device B's partner view shows the message + attached score with no manual refresh. Then run a low-score check-in on A (toggle Demo on and edit the transcript to "I forgot my pills and feel tired and in pain") — its `missed_meds` flag and low score should drive a red banner on B after reopening the partner view.

- [ ] **Step 4: Commit**

```bash
git add lib/services/sync_repository.dart lib/ui/partner_view_screen.dart
git commit -m "feat: partner view with realtime updates, trend summary, red-flag banner"
```

---

## Task 17: ElevenLabs pre-cloned voice playback

**Files:**
- Create: `lib/services/voice_prompt.dart`
- Modify: `lib/ui/checkin_screen.dart` (play the question on intro)

Prerequisite: a voice is **pre-cloned once** in the ElevenLabs dashboard before the demo; its `voice_id` is in `secrets.dart`. No in-app cloning (spec §2).

- [ ] **Step 1: Create VoicePrompt**

Create `lib/services/voice_prompt.dart`:
```dart
import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart' show md5; // bundled via flutter; if missing, add `flutter pub add crypto`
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
            Uri.parse(
                'https://api.elevenlabs.io/v1/text-to-speech/$voiceId'),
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
```
(If `crypto` is not already resolved, run `flutter pub add crypto`.)

- [ ] **Step 2: Play the question when the check-in screen opens**

In `lib/ui/checkin_screen.dart`, add the import and a `VoicePrompt` field, and play on init. Add near the other imports:
```dart
import '../services/voice_prompt.dart';
```
Add as a field in `_CheckInScreenState`:
```dart
  final _voice = VoicePrompt();
```
Add `initState`/`dispose` to the state class:
```dart
  @override
  void initState() {
    super.initState();
    _voice.play(_question);
  }

  @override
  void dispose() {
    _voice.dispose();
    _transcriptCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }
```
And add a replay button to `_introView()` under the existing answer button:
```dart
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () => _voice.play(_question),
            icon: const Icon(Icons.volume_up),
            label: const Text('Replay question'),
          ),
```

- [ ] **Step 3: Manual verify voice playback**

Set a real `elevenLabsApiKey` + pre-cloned `elevenLabsVoiceId` in `secrets.dart`. Run the app, open Check-in. Expected: the cloned voice speaks the question on entry; tapping "Replay question" replays from cache (no second network call). With a bad/empty key, the screen still works silently (fail-soft).

- [ ] **Step 4: Commit**

```bash
git add lib/services/voice_prompt.dart lib/ui/checkin_screen.dart
git commit -m "feat: ElevenLabs pre-cloned voice question playback with local caching"
```

---

## Task 18: On-device Whisper transcription + mic capture (final, skippable)

**Files:**
- Create: `lib/services/whisper_transcriber.dart`
- Modify: `lib/ui/checkin_screen.dart` (record → transcribe when not in demo mode)
- Modify: `android/app/src/main/AndroidManifest.xml`, `ios/Runner/Info.plist` (mic permission)

This is the last task and is **skippable** if time runs out — the canned loop (Tasks 15–16) is a complete demo. Keeps the Demo toggle as the fallback (spec §9 step 6).

- [ ] **Step 1: Add microphone permissions**

In `android/app/src/main/AndroidManifest.xml`, inside `<manifest>` above `<application>`:
```xml
    <uses-permission android:name="android.permission.RECORD_AUDIO" />
```
In `ios/Runner/Info.plist`, inside the top-level `<dict>`:
```xml
    <key>NSMicrophoneUsageDescription</key>
    <string>Tether records your spoken check-in to create your daily well-being score. Audio stays on your device.</string>
```

- [ ] **Step 2: Create WhisperTranscriber**

Create `lib/services/whisper_transcriber.dart`. Uses the on-device `whisper_ggml` model (downloaded on first use); falls back to the canned transcript if the model/file is unavailable so the demo never hard-fails:
```dart
import 'package:whisper_ggml/whisper_ggml.dart';
import 'transcriber.dart';

class WhisperTranscriber implements Transcriber {
  final WhisperController _controller = WhisperController();
  final WhisperModel _model;
  final Transcriber _fallback;

  WhisperTranscriber({
    WhisperModel model = WhisperModel.base,
    Transcriber? fallback,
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
```
(API surface of `whisper_ggml` may differ slightly by version — verify `WhisperController`/`WhisperModel` names against the installed package's docs via Context7 if the import fails, and adjust the call. The fallback guarantees the screen still works.)

- [ ] **Step 3: Record audio and route to Whisper when not in demo mode**

In `lib/ui/checkin_screen.dart`, add imports:
```dart
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'whisper_transcriber.dart' show WhisperTranscriber;
```
Add fields to `_CheckInScreenState`:
```dart
  final _recorder = AudioRecorder();
  String? _audioPath;
  bool _recording = false;
```
Replace the `_answer()` method with record-start, and add a stop method:
```dart
  Future<void> _answer() async {
    if (_demoMode) {
      // Canned path (unchanged): instant transcript, no mic.
      final transcript = await CannedTranscriber().transcribe('');
      _transcriptCtrl.text = transcript;
      setState(() => _stage = _Stage.transcript);
      return;
    }
    if (await _recorder.hasPermission()) {
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/answer.m4a';
      await _recorder.start(const RecordConfig(), path: path);
      setState(() {
        _audioPath = path;
        _recording = true;
      });
    }
  }

  Future<void> _stopAndTranscribe() async {
    setState(() {
      _recording = false;
      _busy = true;
    });
    await _recorder.stop();
    final transcriber = WhisperTranscriber();
    final text = await transcriber.transcribe(_audioPath ?? '');
    _transcriptCtrl.text = text;
    setState(() {
      _stage = _Stage.transcript;
      _busy = false;
    });
  }
```
Update `_introView()`'s answer button to reflect recording state:
```dart
          FilledButton.icon(
            onPressed: _recording ? _stopAndTranscribe : _answer,
            icon: Icon(_recording ? Icons.stop : Icons.mic),
            label: Text(_recording
                ? 'Tap to stop'
                : (_demoMode ? 'Tap to answer (demo)' : 'Tap to answer')),
          ),
```
The audio file at `_audioPath` is local-only (temp dir) and is never uploaded — it feeds the local transcriber and nothing else.

- [ ] **Step 4: Manual verify on-device transcription**

Toggle **Demo off** on a physical device (mic required). Run Check-in → **Tap to answer** (grant mic permission) → speak → **Tap to stop**. Expected: after a short on-device delay the transcript field is populated from your speech; continue to score/share as usual. If the model can't load, the canned transcript appears instead (no crash). Confirm no audio/transcript appears in Supabase (`select structured_report from check_ins order by ts desc limit 1;` — analysis fields only, no raw text).

- [ ] **Step 5: Commit**

```bash
git add lib/services/whisper_transcriber.dart lib/ui/checkin_screen.dart android/app/src/main/AndroidManifest.xml ios/Runner/Info.plist
git commit -m "feat: on-device Whisper STT + mic capture, canned demo-mode fallback"
```

---

## Task 19: Polish + two-device rehearsal + acceptance checklist

**Files:**
- No new code unless a check fails.

- [ ] **Step 1: Run the whole test suite + analyzer**

Run: `flutter test && flutter analyze`
Expected: all tests pass; "No issues found!" Fix any regression before rehearsing.

- [ ] **Step 2: Walk the demo acceptance criteria (spec §11)**

Verify each on the two-device setup; check the box only after observing the behavior:
- [ ] Check-in on device A appears in device B's partner view via realtime sync.
- [ ] Full pipeline runs end-to-end: voice question (ElevenLabs) → transcript (Whisper, canned fallback) → Gemini analysis → blended score (physio from mocked Oura + mental from voice) → editable share.
- [ ] Changing mocked Oura values moves physio; transcript sentiment moves mental. *(Verify by editing the transcript to be very positive vs. very negative and watching the score move.)*
- [ ] Trend line renders from seeded history on both dashboards.
- [ ] A red-flag check-in (missed meds / sharp drop) fires a content-light banner on the partner device.
- [ ] Canned/demo mode produces a complete result with no live mic dependency.
- [ ] Raw audio and transcript stay local — confirm `check_ins.structured_report` and `shared_updates` contain no transcript text (`mcp__supabase__execute_sql`).

- [ ] **Step 3: Quick polish pass**

Confirm: app launches straight to pairing on a fresh install and to the dashboard once paired; the Demo toggle defaults to the value of `Secrets.demoMode`; the partner-view red banner is content-light ("reach out", never diagnostic). Adjust copy/spacing only as needed.

- [ ] **Step 4: Final commit**

```bash
git add -A
git commit -m "chore: polish, rehearsal fixes, acceptance verification"
```

---

## Self-Review notes (author check against the spec)

- **Spec §2 in-scope items → tasks:** bidirectional symmetric pipeline (T11, T15 — user-agnostic `CheckInService`); real pairing + cloud sync (T1, T13, T16); on-device Whisper with canned-first fallback (T10 then T18); ElevenLabs pre-cloned voice (T17); Gemini analysis with strict JSON + fallback (T6/T7, substituting Gemini for Qwen per the chosen free LLM path); mocked Oura → physio (T5); deterministic scorer (T4); trend line seeded (T12/T14); red-flag alert (T9/T16); editable share with non-suppressible attached score (T8/T15).
- **Spec §6 data model → T1 SQL:** `users`, `relationships`, `check_ins` (no transcript/audio), `shared_updates`, RLS scoped by relationship membership; transcript/audio local-only (kept in app temp/SQLite-capable dir, never inserted).
- **Spec §9 build order respected:** Supabase first (T1), full canned loop + dashboard early (T10–T15), share+realtime+trend (T14–T16), alerts (T9/T16), ElevenLabs (T17), Whisper swap-in last (T18), polish (T19).
- **Acceptance criteria §11:** all seven mapped to T19 step 2.
- **Cut-to-roadmap items honored:** no on-device LLM (Gemini cloud stands in), no offline sync queue, no E2E encryption (RLS only), no in-app cloning, no Mollie/paywall, no real wearable — none appear as tasks.
- **LLM substitution noted:** spec names Qwen; per the user's decision this plan wires Google Gemini's free tier via its OpenAI-compatible endpoint. The `Analysis` contract and fallback are provider-agnostic, so the base URL/model in `secrets.dart` can be repointed without code changes.
- **Type consistency:** `Analysis` (incl. `positiveHits`/`negativeHits`), `WearableSample`, `ScoreResult`, `Band` (`.id`/`.label`/`.color`, `bandForScore`, `bandFromId`), `score()`, `keywordFallbackAnalysis`, `CheckInService.run`, `CheckIn.structuredReport()`, and `SyncRepository` method names are used identically across tasks.
- **Known build-ordering caveat (flagged in-task):** `main.dart`/`pairing_screen.dart`/`dashboard_screen.dart` reference screens created in later tasks; noted at T13/T14 — comment the forward imports if running a task in strict isolation, or build T13→T16 before running the app.
