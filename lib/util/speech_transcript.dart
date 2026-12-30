/// Keeps completed phrases while the recognizer revises the current phrase
class SpeechTranscript {
  final Duration phrasePause;

  SpeechTranscript({
    required this.phrasePause,
  });

  String previousPhrases = '';
  String currentPhrase = '';
  Duration lastChange = Duration.zero;

  /// Combines the completed phrases and the latest partial result
  String get transcript => previousPhrases.isEmpty ? currentPhrase : '$previousPhrases $currentPhrase';

  /// Merges a recognition update using elapsed time since listening started
  String update({
    required String recognizedWords,
    required Duration elapsed,
  }) {
    final words = recognizedWords.trim();
    if (words.isEmpty || words == currentPhrase) {
      return transcript;
    }

    /// Some recognizers resume sending the entire transcript after a partial reset
    final incoming = normalize(words);
    if (previousPhrases.isNotEmpty &&
        startsWithPhrase(
          incoming: incoming,
          phrase: previousPhrases,
        )) {
      previousPhrases = '';
    }
    /// Only commit the old text when speech resumes with a fresh phrase
    else if (elapsed - lastChange >= phrasePause &&
        currentPhrase.isNotEmpty &&
        !startsWithPhrase(
          incoming: incoming,
          phrase: currentPhrase,
        )) {
      previousPhrases = transcript;
    }

    currentPhrase = words;
    lastChange = elapsed;
    return transcript;
  }

  /// Compares whole words so a short phrase cannot match part of a longer word
  bool startsWithPhrase({
    required String incoming,
    required String phrase,
  }) {
    final prefix = normalize(phrase);
    return incoming == prefix || incoming.startsWith('$prefix ');
  }

  /// Ignores changes in capitalization and punctuation during recognition
  String normalize(String words) => words
      .toLowerCase()
      .replaceAll(
        RegExp(r'[\s.,!?…]+'),
        ' ',
      )
      .trim();
}
