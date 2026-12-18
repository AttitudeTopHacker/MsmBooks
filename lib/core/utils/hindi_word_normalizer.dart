/// Devanagari / Hindi word cleaning, nukta normalization, and tokenization
/// utilities used during glossary import, page hint indexing, and 3-level
/// offline word lookup.
class HindiWordNormalizer {
  const HindiWordNormalizer._();

  static final RegExp _whitespaceRegex = RegExp(r'\s+');
  static final RegExp _zeroWidthRegex = RegExp('[\u200B\u200C\u200D\uFEFF]');
  static final RegExp _edgePunctuationRegex = RegExp(
    r'^[\s\.,!?;:\x27"\u2018\u2019\u201C\u201D\(\)\[\]\{\}\-\u2013\u2014\u2026/\\|·•।॥]+|[\s\.,!?;:\x27"\u2018\u2019\u201C\u201D\(\)\[\]\{\}\-\u2013\u2014\u2026/\\|·•।॥]+$',
  );

  static const Map<String, String> _precomposedNuktaMap = {
    '\u0958': '\u0915', // क़ -> क
    '\u0959': '\u0916', // ख़ -> ख
    '\u095A': '\u0917', // ग़ -> ग
    '\u095B': '\u091C', // ज़ -> ज
    '\u095E': '\u092B', // फ़ -> फ
    '\u095F': '\u092F', // य़ -> य
    '\u0929': '\u0928', // ऩ -> न
    '\u0931': '\u0930', // ऱ -> र
  };

  static final RegExp _decomposedNuktaRegex = RegExp(
    '([\u0915\u0916\u0917\u091C\u092B\u092F\u0928\u0930])\u093C',
  );

  /// Cleans whitespace and leading/trailing punctuation while keeping nukta
  /// characters intact for exact display and Level-2 exact matching.
  static String cleanDisplayToken(String input) {
    var value = input.replaceAll(_zeroWidthRegex, '').trim();
    value = value.replaceAll(_whitespaceRegex, ' ');
    value = value.replaceAll(_edgePunctuationRegex, '').trim();
    return value;
  }

  /// Strips nukta from Urdu-loan Devanagari letters (both precomposed and
  /// combining forms) and normalizes whitespace & punctuation to produce the
  /// canonical indexed `search_key`.
  static String normalizeToSearchKey(String input) {
    final cleaned = cleanDisplayToken(input);
    if (cleaned.isEmpty) return '';

    final buffer = StringBuffer();
    for (final rune in cleaned.runes) {
      final ch = String.fromCharCode(rune);
      buffer.write(_precomposedNuktaMap[ch] ?? ch);
    }

    var result = buffer.toString().replaceAllMapped(
          _decomposedNuktaRegex,
          (m) => m.group(1)!,
        );

    final normalizedTokens = result
        .split(_whitespaceRegex)
        .map(cleanDisplayToken)
        .where((t) => t.isNotEmpty)
        .toList();

    return normalizedTokens.join(' ').toLowerCase();
  }

  static bool isPhrase(String word) {
    return cleanDisplayToken(word).contains(' ');
  }

  /// Splits a line of Hindi text into raw display tokens preserving punctuation.
  static List<String> tokenizeLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return const [];
    return trimmed
        .split(_whitespaceRegex)
        .where((t) => t.isNotEmpty)
        .toList(growable: false);
  }

  /// Deduplicates and cleans related Hindi words preserving order.
  static List<String> mergeRelatedWords(
    Iterable<String> existing,
    Iterable<String> incoming,
  ) {
    final seen = <String>{};
    final result = <String>[];
    for (final raw in [...existing, ...incoming]) {
      final cleaned = raw.replaceAll(_zeroWidthRegex, '').trim();
      if (cleaned.isEmpty) continue;
      if (seen.add(cleaned)) {
        result.add(cleaned);
      }
    }
    return result;
  }
}
