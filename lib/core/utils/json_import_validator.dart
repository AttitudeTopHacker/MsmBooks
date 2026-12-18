import 'dart:convert';

import 'package:msm_books/core/utils/hindi_word_normalizer.dart';
import 'package:msm_books/data/models/page_model.dart';

class ValidatedPageInput {
  const ValidatedPageInput({
    required this.pageNumber,
    required this.lines,
  });

  final int pageNumber;
  final List<BookLine> lines;
}

class ValidatedGlossaryInput {
  const ValidatedGlossaryInput({
    required this.word,
    required this.searchKey,
    required this.isPhrase,
    required this.relatedWords,
  });

  final String word;
  final String searchKey;
  final bool isPhrase;
  final List<String> relatedWords;
}

class ValidatedImportPayload {
  const ValidatedImportPayload({
    required this.pages,
    required this.glossary,
    required this.totalLines,
    required this.warnings,
  });

  final List<ValidatedPageInput> pages;
  final List<ValidatedGlossaryInput> glossary;
  final int totalLines;
  final List<String> warnings;
}

class JsonImportValidationException implements Exception {
  const JsonImportValidationException(this.errors);
  final List<String> errors;

  @override
  String toString() => errors.join('\n');
}

class JsonImportValidator {
  const JsonImportValidator._();

  /// Strips optional ```json ... ``` markdown wrappers that LLMs sometimes add.
  static String stripCodeFences(String raw) {
    var trimmed = raw.trim();
    if (trimmed.startsWith('```')) {
      final firstNewline = trimmed.indexOf('\n');
      if (firstNewline != -1) {
        trimmed = trimmed.substring(firstNewline + 1);
      }
      if (trimmed.endsWith('```')) {
        trimmed = trimmed.substring(0, trimmed.length - 3);
      }
    }
    return trimmed.trim();
  }

  /// Validates and normalizes JSON matching the MsmBooks Section 6 contract.
  /// Throws [JsonImportValidationException] if any required field is invalid.
  static ValidatedImportPayload validateAndParse(String rawJson) {
    final cleanedJson = stripCodeFences(rawJson);
    if (cleanedJson.isEmpty) {
      throw const JsonImportValidationException([
        'JSON input is empty. Paste the JSON returned by Gemini.',
      ]);
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(cleanedJson);
    } on FormatException catch (e) {
      throw JsonImportValidationException([
        'Invalid JSON syntax: ${e.message}',
      ]);
    }

    if (decoded is! Map<String, dynamic>) {
      throw const JsonImportValidationException([
        'Root JSON value must be an object with "pages" and optional "glossary".',
      ]);
    }

    final errors = <String>[];
    final warnings = <String>[];

    final rawPages = decoded['pages'];
    if (rawPages is! List || rawPages.isEmpty) {
      errors.add('"pages" must be a non-empty JSON array.');
    }

    final parsedPages = <ValidatedPageInput>[];
    final seenPageNumbers = <int>{};
    var totalLines = 0;

    if (rawPages is List) {
      for (var i = 0; i < rawPages.length; i++) {
        final item = rawPages[i];
        if (item is! Map<String, dynamic>) {
          errors.add('pages[$i] must be a JSON object.');
          continue;
        }

        final rawPageNo = item['page_number'];
        if (rawPageNo is! int || rawPageNo < 1) {
          errors.add('pages[$i].page_number must be an integer >= 1.');
          continue;
        }
        if (!seenPageNumbers.add(rawPageNo)) {
          errors.add(
            'Duplicate page_number $rawPageNo found inside the pasted JSON.',
          );
          continue;
        }

        final rawLines = item['lines'];
        if (rawLines is! List || rawLines.isEmpty) {
          errors.add(
            'Page $rawPageNo: "lines" must be a non-empty array of line objects.',
          );
          continue;
        }

        final lines = <BookLine>[];
        final seenLineNos = <int>{};
        for (var j = 0; j < rawLines.length; j++) {
          final rawLine = rawLines[j];
          if (rawLine is! Map<String, dynamic>) {
            errors.add('Page $rawPageNo, lines[$j] must be a JSON object.');
            continue;
          }

          final rawLineNo = rawLine['line_no'];
          if (rawLineNo is! int || rawLineNo < 1) {
            errors.add(
              'Page $rawPageNo, lines[$j].line_no must be an integer >= 1.',
            );
            continue;
          }
          if (!seenLineNos.add(rawLineNo)) {
            warnings.add(
              'Page $rawPageNo has duplicate line_no $rawLineNo; preserving import order.',
            );
          }

          final urdu = rawLine['urdu'];
          final hindi = rawLine['hindi'];
          if (urdu is! String) {
            errors.add('Page $rawPageNo, line $rawLineNo: "urdu" must be a string.');
            continue;
          }
          if (hindi is! String || hindi.trim().isEmpty) {
            errors.add(
              'Page $rawPageNo, line $rawLineNo: "hindi" must be a non-empty string.',
            );
            continue;
          }

          lines.add(
            BookLine(
              lineNo: rawLineNo,
              urdu: urdu.trim(),
              hindi: hindi.trim(),
            ),
          );
        }

        lines.sort((a, b) => a.lineNo.compareTo(b.lineNo));
        totalLines += lines.length;
        parsedPages.add(
          ValidatedPageInput(pageNumber: rawPageNo, lines: lines),
        );
      }
    }

    final mergedGlossaryByKey = <String, ValidatedGlossaryInput>{};
    final rawGlossary = decoded['glossary'];
    if (rawGlossary != null) {
      if (rawGlossary is! List) {
        errors.add('"glossary" must be an array when provided.');
      } else {
        for (var i = 0; i < rawGlossary.length; i++) {
          final item = rawGlossary[i];
          if (item is! Map<String, dynamic>) {
            errors.add('glossary[$i] must be a JSON object.');
            continue;
          }

          final rawWord = item['word'];
          if (rawWord is! String || rawWord.trim().isEmpty) {
            errors.add('glossary[$i].word must be a non-empty string.');
            continue;
          }

          final rawRelated = item['related_words'];
          if (rawRelated is! List) {
            errors.add('glossary[$i].related_words must be an array of strings.');
            continue;
          }

          final cleanedRelated = <String>[];
          for (final rw in rawRelated) {
            if (rw is! String) {
              errors.add(
                'glossary[$i].related_words contains a non-string value.',
              );
              continue;
            }
            final t = rw.trim();
            if (t.isNotEmpty) {
              cleanedRelated.add(t);
            }
          }

          if (cleanedRelated.isEmpty) {
            errors.add(
              'glossary[$i] ("$rawWord") must have at least 1 non-empty related word.',
            );
            continue;
          }

          final displayWord = HindiWordNormalizer.cleanDisplayToken(rawWord);
          final searchKey = HindiWordNormalizer.normalizeToSearchKey(displayWord);
          if (displayWord.isEmpty || searchKey.isEmpty) {
            errors.add('glossary[$i].word ("$rawWord") has no searchable characters.');
            continue;
          }

          final isPhrase = HindiWordNormalizer.isPhrase(displayWord);
          final existing = mergedGlossaryByKey[searchKey];
          if (existing != null) {
            mergedGlossaryByKey[searchKey] = ValidatedGlossaryInput(
              word: existing.word,
              searchKey: searchKey,
              isPhrase: existing.isPhrase || isPhrase,
              relatedWords: HindiWordNormalizer.mergeRelatedWords(
                existing.relatedWords,
                cleanedRelated,
              ),
            );
          } else {
            mergedGlossaryByKey[searchKey] = ValidatedGlossaryInput(
              word: displayWord,
              searchKey: searchKey,
              isPhrase: isPhrase,
              relatedWords: HindiWordNormalizer.mergeRelatedWords(
                const [],
                cleanedRelated,
              ),
            );
          }
        }
      }
    }

    if (errors.isNotEmpty) {
      throw JsonImportValidationException(errors);
    }

    parsedPages.sort((a, b) => a.pageNumber.compareTo(b.pageNumber));

    return ValidatedImportPayload(
      pages: parsedPages,
      glossary: mergedGlossaryByKey.values.toList(growable: false),
      totalLines: totalLines,
      warnings: warnings,
    );
  }

  static const String sampleImportJson = '''{
  "pages": [
    {
      "page_number": 1,
      "lines": [
        {
          "line_no": 1,
          "urdu": "سردیوں کی ایک خاموش شام تھی۔",
          "hindi": "सर्दियों की एक ख़ामोश शाम थी।"
        },
        {
          "line_no": 2,
          "urdu": "باہر ہلکی ہلکی بوندا باندی ہو رہی تھی اور دل میں عجب بے چینی تھی۔",
          "hindi": "बाहर हल्की हल्की बूँदा बांदी हो रही थी और दिल में अजब बे चैनी थी।"
        },
        {
          "line_no": 3,
          "urdu": "وہ کھڑکی کے پاس منتظر بیٹھا زندگی کے گزرے لمحوں کو یاد کر رہا تھا۔",
          "hindi": "वह खिड़की के पास मुंतज़िर बैठा ज़िंदगी के गुज़रे लम्हों को याद कर रहा था।"
        }
      ]
    }
  ],
  "glossary": [
    {
      "word": "ख़ामोश",
      "related_words": ["शांत", "चुपचाप", "सन्नाटा"]
    },
    {
      "word": "बूँदा बांदी",
      "related_words": ["हल्की बारिश", "फुहार", "रिमझिम"]
    },
    {
      "word": "बे चैनी",
      "related_words": ["घबराहट", "अधीरता", "व्याकुलता"]
    },
    {
      "word": "मुंतज़िर",
      "related_words": ["प्रतीक्षारत", "इंतज़ार करने वाला"]
    },
    {
      "word": "ज़िंदगी",
      "related_words": ["जीवन", "हयात", "ज़िंदगानी"]
    }
  ]
}''';
}
