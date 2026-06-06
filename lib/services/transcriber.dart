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
