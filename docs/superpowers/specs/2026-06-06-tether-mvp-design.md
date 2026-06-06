# Tether — Hackathon MVP Design

**Date:** 2026-06-06
**Status:** Approved, ready for implementation planning
**Time budget:** 4–5 hours (live hackathon build)
**Source vision:** `/Users/hiwunder/Downloads/tether-prd.md` (full PRD) — this spec is the deliberately-trimmed MVP slice.

---

## 1. One-liner

A two-way daily voice check-in for people in a caring relationship (e.g. adult child + aging parent). A familiar voice asks how you are, you answer out loud, and the app turns it into a well-being score (0–100) plus a short, editable message. Both people check in, both have a dashboard, both see each other's honest update.

This MVP demonstrates the full AI loop and a real two-device paired sync. The on-device-LLM / fully-offline "moat" from the PRD is named as roadmap, not built.

## 2. Scope decisions (explicit)

### In scope
- **Bidirectional** check-in: the pipeline is user-agnostic (anyone checks in, shares with their paired partner). Both directions work; data model is symmetric.
- **Real pairing + cloud sync** via Supabase (pair code → relationship; realtime partner view).
- **On-device Whisper** speech-to-text, with a **canned/deterministic fallback transcript built first** (FR-6) so the live demo never hard-fails.
- **ElevenLabs** personalized caretaker voice — a **pre-cloned** voice_id created once before the demo (no in-app cloning UI).
- **Qwen (cloud LLM)** analysis: transcript → structured fields + sentiment + one-line summary.
- **Mocked Oura wearable** data (sleep hrs, resting HR, steps) feeding the physio subscore. Mock only — no real Oura/HealthKit integration.
- **Deterministic scoring algorithm** (PRD heuristic) blending physio + mental subscores.
- **Trend line** on the dashboard (seeded with a few historical check-ins).
- **Red-flag alert** to the partner (content-light: missed meds / sharp score drop / missed check-ins).
- **Editable share message** pre-filled by score band, with the score auto-attached.

### Cut to roadmap (NOT built in MVP)
- On-device LLM (Gemma/Qwen 1–3B) — Qwen cloud stands in.
- Full offline check-in + offline scoring + sync queue/outbox (demo runs online).
- End-to-end encryption of relayed updates — **Supabase RLS only** for the demo.
- In-app voice cloning flow — voice is pre-cloned once before the demo.
- Mollie / subscription / paywall (FR-16).
- Real wearable / HealthKit / Health Connect integration — mocked instead.

## 3. Architecture

Single Flutter app, symmetric for both users. **Option A: direct API calls** — the app calls Qwen and ElevenLabs directly; API keys live in a local, un-committed config file. Supabase is used only for auth, pairing, and storing/syncing shared updates.

```
┌─────────────────────── Flutter app (both devices) ───────────────────────┐
│  Check-in flow:                                                            │
│   ElevenLabs (pre-cloned voice_id) ──► question audio (cached locally)     │
│        │ tap to answer                                                     │
│   Mic ──► on-device Whisper (whisper.cpp/ggml plugin) ──► transcript        │
│        │            └─ CANNED FALLBACK transcript (built FIRST)             │
│   transcript ──► Qwen (cloud) ──► {structured fields, sentiment, summary}  │
│   MockOuraProvider ──► {sleepHrs, restHR, steps}                           │
│        │                                                                   │
│   Scorer (pure fn: Analysis + WearableSample) ──► score 0–100 + band       │
│        │                                                                   │
│   Editable share message (pre-filled by band) + attached score            │
└────────────────────────────────┬─────────────────────────────────────────┘
                                  ▼ write (local-first, then push)
                    ┌──────── Supabase ────────────┐
                    │ auth (anonymous)             │
                    │ relationships (pair code)    │
                    │ check_ins / shared_updates   │ ◄── partner device reads (realtime)
                    │ RLS scoped by relationship   │
                    └──────────────────────────────┘
```

**Security note (roadmap):** direct client-side API keys and RLS-only (no E2E) are acceptable for a hackathon demo. Moving Qwen/ElevenLabs calls behind Supabase Edge Functions and adding client-side E2E encryption are explicit Phase-2 items.

## 4. Components

Each component has one clear purpose, a well-defined interface, and is independently testable.

1. **VoicePrompt** — `play(question, voiceId)`. Fetch ElevenLabs audio for the question, cache locally, play from cache. Input: question text + voice_id. Output: playable cached audio.
2. **Transcriber** — interface `Future<String> transcribe(audio)`. Two implementations:
   - `CannedTranscriber` (built first; returns a fixed realistic transcript; toggled in demo mode).
   - `WhisperTranscriber` (on-device whisper.cpp/ggml via Flutter plugin).
3. **Analyzer** — `Future<Analysis> analyze(transcript)`. Calls Qwen with a strict JSON schema. Returns typed `Analysis {mood, energy, sleep, activity, medsTaken: bool, sentiment, summary}`. Deterministic keyword fallback if the call fails or returns malformed JSON.
4. **WearableProvider** — interface `WearableSample sampleFor(userId, date)`. MVP implementation `MockOuraProvider` returns realistic varying Oura-style values (sleep 6–8h, resting HR 58–70, steps 1k–6k). A real provider is a future second implementation — no other code changes.
5. **Scorer** — pure function `score(Analysis, WearableSample) → {score, band, subscores, flags}`. No I/O. Uses the PRD heuristic verbatim (§5). Fully unit-testable.
6. **ShareComposer** — band → default message (Appendix B of PRD); user edits freely; score auto-attached and not silently suppressible.
7. **SyncRepository** — write check-in/share locally first, then push to Supabase. Partner view subscribes to Supabase realtime. Append-only per user/day; last-write-wins.
8. **AlertEngine** — on an incoming shared update, evaluate thresholds (missed meds, score drop ≥ threshold, ≥ N missed days) → content-light banner / notification to the partner. Framed as "reach out," never diagnostic.

## 5. Scoring algorithm (PRD heuristic, verbatim)

```
physio = clamp(50 + (sleepHrs-6.5)*9 - (restHR-66)*0.9 + (steps-2500)/220, 0, 100)
mental = clamp(68 + (positiveHits - negativeHits)*9 - (missedMeds ? 12 : 0), 0, 100)
score  = clamp(round(0.5*physio + 0.5*mental), 38, 96)
```

- `sleepHrs`, `restHR`, `steps` come from **MockOuraProvider** (the physio half is now real input, not voice-only).
- `positiveHits` / `negativeHits` / sentiment come from the **Analyzer** (Qwen). `missedMeds` is the deterministic yes/no field.

**Bands** (drive color, message, alerting):
- 80–100 **Thriving** · 66–79 **Steady** · 52–65 **Keep an eye** · <52 **Worth a call**

## 6. Data model (Supabase)

- `users` (id, name, role, voice_clone_id nullable, notif_time)
- `relationships` (id, pair_code, member_a, member_b)
- `check_ins` (id, user_id, ts, structured_report jsonb [includes mocked wearable fields], score, band, flags) — **no transcript or audio synced**
- `shared_updates` (id, from_user, to_user, message, attached_score, band, created_at)
- **RLS:** a user sees only rows belonging to relationships they're a member of.
- **Local-only (never synced):** raw audio + transcript (local SQLite / SharedPreferences) — preserves the privacy story.

## 7. Data flow

Check-in completes locally → score shown immediately → user edits & sends → `shared_update` row written to Supabase → partner device receives via realtime subscription → partner view renders message + attached score + trend → AlertEngine fires a content-light banner if a red flag is present.

## 8. UI surfaces

- **Check-in screen:** plays the caretaker-voice question → tap to answer → tap to stop → shows transcript (editable) → score result + band → editable share message → send. Demo-mode toggle for canned transcript.
- **Dashboard (per user, private by default):** today's score + band, trend line (seeded history), structured fields (mood, energy, sleep, activity, meds — matching the Analyzer output) and a wearable card labeled "Oura · demo data."
- **Partner view:** latest shared update (message + attached score + short trend summary). Warm, glanceable, not clinical. Red-flag banner when applicable.
- **Pairing:** enter/generate a pair code to form a relationship.

## 9. Build order (de-risked — the demo never hard-fails)

1. Supabase project + schema + anonymous auth + pairing by code.
2. Check-in UI skeleton with **CannedTranscriber** → Analyzer → **MockOuraProvider** → Scorer → dashboard. Full loop working end-to-end on canned data first. (`MockOuraProvider` is ~15 lines and slots in here.)
3. Share + Supabase write + partner realtime view + trend line (seed historical rows).
4. Red-flag alert banner.
5. ElevenLabs pre-cloned voice playback.
6. Swap in real on-device Whisper; keep canned as a demo-mode toggle.
7. Polish + rehearse the two-device demo.

## 10. Non-goals (this MVP)

- Not a medical device / not diagnosis — monitoring + triage with refer-out on red flags.
- Not real-time video/call.
- Not a social network — scoped to paired relationships.
- No dynamic cloud generation of sensitive question text (questions are fixed; see PRD Appendix A).

## 11. Acceptance criteria (demo)

- [ ] Two paired devices: a check-in on device A appears in device B's partner view via realtime sync.
- [ ] Check-in pipeline runs end-to-end: voice question (ElevenLabs) → transcript (Whisper, with canned fallback) → Qwen analysis → blended score (physio from mocked Oura + mental from voice) → editable share.
- [ ] Score reflects both halves: changing mocked Oura values moves the physio subscore; transcript sentiment moves the mental subscore.
- [ ] Trend line renders from seeded history.
- [ ] A red-flag check-in (missed meds / sharp drop) fires a content-light banner on the partner device.
- [ ] Canned/demo mode produces a complete result with no live mic dependency.
- [ ] Raw audio and transcript stay local (never written to Supabase).
```
