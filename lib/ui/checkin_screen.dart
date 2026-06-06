import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import '../main.dart' show repo;
import '../config/secrets.dart';
import '../models/check_in.dart';
import '../services/analyzer.dart';
import '../services/check_in_service.dart';
import '../services/share_composer.dart';
import '../services/transcriber.dart';
import '../services/voice_prompt.dart';
import '../services/wearable_provider.dart';
import '../services/whisper_transcriber.dart' show WhisperTranscriber;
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
  final _voice = VoicePrompt();
  final _recorder = AudioRecorder();
  String? _audioPath;
  bool _recording = false;

  @override
  void initState() {
    super.initState();
    _voice.play(_question);
  }

  @override
  void dispose() {
    _voice.dispose();
    _recorder.dispose();
    _transcriptCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _answer() async {
    if (_demoMode) {
      // Canned path: instant transcript, no mic.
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
      message: '${_messageCtrl.text}\n\n${attachScoreLine(c.score, c.band)}',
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
            onPressed: _recording ? _stopAndTranscribe : _answer,
            icon: Icon(_recording ? Icons.stop : Icons.mic),
            label: Text(_recording
                ? 'Tap to stop'
                : (_demoMode ? 'Tap to answer (demo)' : 'Tap to answer')),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () => _voice.play(_question),
            icon: const Icon(Icons.volume_up),
            label: const Text('Replay question'),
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
          FilledButton(onPressed: _analyze, child: const Text('Get my score')),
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
