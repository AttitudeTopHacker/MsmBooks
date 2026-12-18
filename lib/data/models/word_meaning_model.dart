class WordMeaningModel {
  const WordMeaningModel({
    required this.id,
    required this.word,
    required this.searchKey,
    required this.isPhrase,
    required this.relatedWords,
    required this.updatedAt,
    this.pendingSync = false,
  });

  final String id;
  final String word;
  final String searchKey;
  final bool isPhrase;
  final List<String> relatedWords;
  final DateTime updatedAt;
  final bool pendingSync;
}

enum WordMatchLevel {
  phraseExact('Phrase Match'),
  phraseNormalized('Phrase (Normalized)'),
  wordExact('Exact Match'),
  wordNormalized('Normalized Match');

  const WordMatchLevel(this.label);
  final String label;
}

class WordLookupResult {
  const WordLookupResult({
    required this.queriedWord,
    this.entry,
    this.matchLevel,
  });

  final String queriedWord;
  final WordMeaningModel? entry;
  final WordMatchLevel? matchLevel;

  bool get found => entry != null;
}
