/// Generates the Universal Gemini Pro 2-Step Clarity & Transliteration Prompt
/// for the currently open book.
///
/// Intentionally omits `book_title` so the Flutter app attaches `book_id`
/// directly on import, avoiding mismatched titles or duplicate-title errors.
class GeminiPromptBuilder {
  const GeminiPromptBuilder._();

  static String buildPrompt({required int startPage}) {
    final safeStartPage = startPage < 1 ? 1 : startPage;
    return '''
You are preparing Urdu-to-Hindi (Devanagari) script transliteration pages for MsmBooks.

STRICT RULES:
1. TRANSLITERATION ONLY — NOT TRANSLATION:
   - Keep every Urdu word intact and convert ONLY the script to exact Hindi (Devanagari) pronunciation with proper nukta (क़, ख़, ग़, ज़, फ़) where needed.
   - Never replace Urdu words with Hindi synonyms inside the lines!
2. LINE-BY-LINE ALIGNMENT:
   - Preserve exact Urdu line order (`line_no`: 1, 2, 3...) and pair each Urdu line with its exact Hindi transliteration.
3. PAGE NUMBERING:
   - Start `page_number` at $safeStartPage and increment sequentially ($safeStartPage, ${safeStartPage + 1}, ...) matching the uploaded page images in order.

2-STEP CLARITY WORKFLOW (MANDATORY):
- STEP 1 (Clarity Check FIRST):
  Inspect all uploaded page images carefully for ink smudges, blur, cut-off margins, faded letters, or ambiguous Urdu words.
  If ANY word is unclear or doubtful, DO NOT output JSON yet!
  Output ONLY a numbered list of doubtful words using this format:
  `Page No | Line No | Surrounding Context | Best Guess`
  and ask me to confirm or correct them.

- STEP 2 (100% Clean JSON Output):
  Only when ALL words are clear (or right after I confirm your Step 1 list), output ONLY valid raw JSON (no extra commentary) strictly following this schema:

{
  "pages": [
    {
      "page_number": $safeStartPage,
      "lines": [
        {
          "line_no": 1,
          "urdu": "سردیوں کی ایک خاموش شام تھی۔",
          "hindi": "सर्दियों की एक ख़ामोश शाम थी।"
        }
      ]
    }
  ],
  "glossary": [
    {
      "word": "ख़ामोश",
      "related_words": ["शांत", "चुपचाप", "सन्नाटा"]
    }
  ]
}

GLOSSARY INSTRUCTIONS:
- Include only difficult / literary Urdu words or 2-word Urdu phrases (written in the exact Hindi transliterated form used in `hindi` lines, e.g., "ख़ामोश", "बूँदा बांदी").
- For each entry, provide 2 to 4 simple, everyday Hindi `related_words`.
''';
  }
}
