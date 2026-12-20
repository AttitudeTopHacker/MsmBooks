import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:msm_books/core/utils/gemini_prompt_builder.dart';
import 'package:msm_books/core/utils/hindi_word_normalizer.dart';
import 'package:msm_books/core/utils/json_import_validator.dart';
import 'package:msm_books/core/widgets/app_error_page.dart';
import 'package:msm_books/data/local/app_database.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/data/models/page_model.dart';
import 'package:msm_books/data/models/word_meaning_model.dart';
import 'package:msm_books/data/remote/supabase_auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('HindiWordNormalizer', () {
    test('normalizes precomposed and combining nukta forms identically', () {
      // Precomposed ख़ = \u0959, decomposed = ख + \u093C
      const precomposed = '\u0959ामोश';
      const decomposed = 'ख\u093Cामोश';
      const plain = 'खामोश';

      expect(HindiWordNormalizer.normalizeToSearchKey(precomposed), plain);
      expect(HindiWordNormalizer.normalizeToSearchKey(decomposed), plain);
      expect(HindiWordNormalizer.normalizeToSearchKey('“ज़िंदगी,”'), 'जिंदगी');
      expect(HindiWordNormalizer.normalizeToSearchKey('क़लम।'), 'कलम');
      expect(HindiWordNormalizer.normalizeToSearchKey('ग़म?'), 'गम');
      expect(HindiWordNormalizer.normalizeToSearchKey('फ़र्ज़!'), 'फर्ज');
    });

    test('detects phrases and merges related words without duplicates', () {
      expect(HindiWordNormalizer.isPhrase('बूँदा बांदी'), isTrue);
      expect(HindiWordNormalizer.isPhrase('ख़ामोश'), isFalse);

      final merged = HindiWordNormalizer.mergeRelatedWords(
        ['शांत', 'चुपचाप'],
        ['चुपचाप', 'सन्नाटा', '  '],
      );
      expect(merged, ['शांत', 'चुपचाप', 'सन्नाटा']);
    });
  });

  group('JsonImportValidator', () {
    test('parses fenced JSON and deduplicates glossary variants', () {
      const fenced = '''```json
{
  "pages": [
    {
      "page_number": 2,
      "lines": [
        {"line_no": 1, "urdu": "آج موسم اچھا ہے۔", "hindi": "आज मौसम अच्छा है।"}
      ]
    }
  ],
  "glossary": [
    {"word": "ख़ामोश", "related_words": ["शांत", "चुपचाप"]},
    {"word": "खामोश", "related_words": ["चुपचाप", "सन्नाटा"]}
  ]
}
```''';

      final parsed = JsonImportValidator.validateAndParse(fenced);
      expect(parsed.pages.length, 1);
      expect(parsed.pages.first.pageNumber, 2);
      expect(parsed.glossary.length, 1);
      expect(parsed.glossary.first.searchKey, 'खामोश');
      expect(parsed.glossary.first.relatedWords, ['शांत', 'चुपचाप', 'सन्नाटा']);
    });

    test('rejects invalid page numbers, duplicates, and empty related words',
        () {
      const invalid = '''{
        "pages": [
          {"page_number": 0, "lines": []},
          {"page_number": 1, "lines": [{"line_no": 1, "urdu": "x", "hindi": ""}]},
          {"page_number": 1, "lines": [{"line_no": 1, "urdu": "x", "hindi": "y"}]}
        ],
        "glossary": [
          {"word": "ख़ामोश", "related_words": []}
        ]
      }''';

      expect(
        () => JsonImportValidator.validateAndParse(invalid),
        throwsA(isA<JsonImportValidationException>()),
      );
    });
  });

  group('GeminiPromptBuilder', () {
    test('injects startPage and omits book_title', () {
      final prompt = GeminiPromptBuilder.buildPrompt(startPage: 47);
      expect(prompt.contains('"page_number": 47'), isTrue);
      expect(prompt.contains('book_title'), isFalse);
      expect(prompt.contains('STEP 1'), isTrue);
      expect(prompt.contains('STEP 2'), isTrue);
    });
  });

  group('AppDatabase & 3-Level Word Lookup', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    test('only published books appear in watchPublishedBooks', () async {
      final now = DateTime.now().toUtc();
      await db.upsertBooks([
        BooksCompanion.insert(
          id: 'b-draft',
          ownerId: 'user-1',
          titleHindi: 'ड्राफ़्ट किताब',
          status: const Value('draft'),
          totalPages: const Value(1),
          createdAt: now,
          updatedAt: now,
        ),
        BooksCompanion.insert(
          id: 'b-pub',
          ownerId: 'user-1',
          ownerName: const Value('Mohd Salman (Movin)'),
          titleHindi: 'पब्लिश्ड किताब',
          status: const Value('published'),
          totalPages: const Value(2),
          createdAt: now,
          updatedAt: now,
        ),
      ]);

      final published = await db.watchPublishedBooks().first;
      expect(published.length, 1);
      expect(published.first.id, 'b-pub');
      expect(published.first.ownerName, 'Mohd Salman (Movin)');
      expect(published.first.status, BookStatus.published);

      final owned = await db.watchBooksByOwner('user-1').first;
      expect(owned.length, 2);
    });

    test('3-level lookup prioritizes 2-word phrases, exact match, then normalized',
        () async {
      await db.upsertSingleWordMeaning(
        word: 'बूँदा बांदी',
        relatedWords: ['हल्की बारिश', 'फुहार'],
      );
      await db.upsertSingleWordMeaning(
        word: 'बे चैनी',
        relatedWords: ['घबराहट', 'अधीरता'],
      );
      await db.upsertSingleWordMeaning(
        word: 'ख़ामोश',
        relatedWords: ['शांत', 'चुपचाप'],
      );

      // Level 1a: current + next
      final phraseForward = await db.lookupWord3Level(
        currentToken: 'बूँदा',
        prevToken: 'हल्की',
        nextToken: 'बांदी',
      );
      expect(phraseForward.found, isTrue);
      expect(phraseForward.entry!.word, 'बूँदा बांदी');
      expect(phraseForward.matchLevel, WordMatchLevel.phraseExact);

      // Level 1b: prev + current
      final phraseBackward = await db.lookupWord3Level(
        currentToken: 'चैनी',
        prevToken: 'बे',
        nextToken: 'थी।',
      );
      expect(phraseBackward.found, isTrue);
      expect(phraseBackward.entry!.word, 'बे चैनी');
      expect(phraseBackward.matchLevel, WordMatchLevel.phraseExact);

      // Level 2: Exact single word
      final exact = await db.lookupWord3Level(
        currentToken: 'ख़ामोश',
        prevToken: 'एक',
        nextToken: 'शाम',
      );
      expect(exact.found, isTrue);
      expect(exact.matchLevel, WordMatchLevel.wordExact);

      // Level 3: Normalized nukta-free + punctuation stripped
      final normalized = await db.lookupWord3Level(
        currentToken: '“खामोश,”',
        prevToken: 'एक',
        nextToken: 'शाम',
      );
      expect(normalized.found, isTrue);
      expect(normalized.entry!.word, 'ख़ामोश');
      expect(normalized.matchLevel, WordMatchLevel.wordNormalized);

      // Batch hint keys
      final hintKeys = await db.findExistingSearchKeysForLines(const [
        BookLine(
          lineNo: 1,
          urdu: 'test',
          hindi: 'हल्की बूँदा बांदी में खामोश शाम।',
        ),
      ]);
      expect(hintKeys.contains('बूँदा बांदी'), isTrue);
      expect(hintKeys.contains('खामोश'), isTrue);
    });
  });

  test('v1->v2 migration adds owner_name and purges legacy offline sample book',
      () async {
    final migratedDb = AppDatabase(
      NativeDatabase.memory(
        setup: (rawDb) {
          rawDb.execute('''
            CREATE TABLE books (
              id TEXT NOT NULL PRIMARY KEY,
              owner_id TEXT NOT NULL,
              title_urdu TEXT NULL,
              title_hindi TEXT NOT NULL,
              status TEXT NOT NULL DEFAULT 'draft',
              total_pages INTEGER NOT NULL DEFAULT 0,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              pending_sync INTEGER NOT NULL DEFAULT 0
            );
            CREATE TABLE pages (
              id TEXT NOT NULL PRIMARY KEY,
              book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE,
              page_number INTEGER NOT NULL,
              lines_json TEXT NOT NULL,
              updated_at INTEGER NOT NULL,
              pending_sync INTEGER NOT NULL DEFAULT 0
            );
            CREATE TABLE reading_progress (
              book_id TEXT NOT NULL PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
              last_page_number INTEGER NOT NULL DEFAULT 1,
              updated_at INTEGER NOT NULL
            );
            CREATE TABLE word_meanings (
              id TEXT NOT NULL PRIMARY KEY,
              word TEXT NOT NULL,
              search_key TEXT NOT NULL UNIQUE,
              is_phrase INTEGER NOT NULL DEFAULT 0,
              related_words_json TEXT NOT NULL,
              updated_at INTEGER NOT NULL,
              pending_sync INTEGER NOT NULL DEFAULT 0
            );
            CREATE TABLE sync_metadata (
              key TEXT NOT NULL PRIMARY KEY,
              value TEXT NOT NULL
            );
            INSERT INTO books (id, owner_id, title_urdu, title_hindi, status, total_pages, created_at, updated_at, pending_sync)
            VALUES
              ('00000000-0000-4000-8000-000000000001', 'offline-sample', 'نمونہ', 'नमूना किताब', 'published', 1, 1700000000, 1700000000, 1),
              ('user-book-1', 'b0b7f827-b306-4418-a8f2-d1c891de8463', 'سردیوں کی شام', 'सर्दियों की शाम', 'published', 1, 1700000000, 1700000000, 0);
            INSERT INTO pages (id, book_id, page_number, lines_json, updated_at, pending_sync)
            VALUES ('sample-p1', '00000000-0000-4000-8000-000000000001', 1, '[]', 1700000000, 1);
            PRAGMA user_version = 1;
          ''');
        },
      ),
    );
    addTearDown(migratedDb.close);

    final published = await migratedDb.watchPublishedBooks().first;
    expect(published.map((b) => b.id).toList(), ['user-book-1']);
    expect(published.first.ownerName, isNull);
    expect(
      await migratedDb.getBookById('00000000-0000-4000-8000-000000000001'),
      isNull,
    );
    expect(
      await migratedDb.getCachedPagesCount(
        '00000000-0000-4000-8000-000000000001',
      ),
      0,
    );
  });

  group('Android Native Google Sign-In error mapping', () {
    test('treats explicit user cancellation as StateError signInCancelled', () {
      final mapped = SupabaseAuthService.mapNativeGoogleSignInException(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
          description: 'activity is cancelled by the user.',
        ),
      );
      expect(mapped, isA<StateError>());
      expect(mapped.toString(), contains('cancelled'));
      expect(AppErrorInfo.from(mapped).kind, AppErrorKind.signInCancelled);
      expect(AppErrorPage.shouldOpenFullPage(mapped), isFalse);
    });

    test('preserves non-user Credential Manager rejection under canceled code',
        () {
      final mapped = SupabaseAuthService.mapNativeGoogleSignInException(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
          description: '[28444] Developer console is not set up correctly.',
        ),
      );
      expect(mapped, isA<AuthException>());
      expect((mapped as AuthException).message, contains('28444'));
      expect(AppErrorInfo.from(mapped).kind, AppErrorKind.signInFailed);
      expect(AppErrorPage.shouldOpenFullPage(mapped), isTrue);
    });
  });
}
