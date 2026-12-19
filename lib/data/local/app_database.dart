import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:msm_books/core/utils/hindi_word_normalizer.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/data/models/page_model.dart';
import 'package:msm_books/data/models/word_meaning_model.dart';
import 'package:uuid/uuid.dart';

part 'app_database.g.dart';

@TableIndex(name: 'idx_books_status_updated', columns: {#status, #updatedAt})
@TableIndex(name: 'idx_books_owner_updated', columns: {#ownerId, #updatedAt})
class Books extends Table {
  TextColumn get id => text()();
  TextColumn get ownerId => text()();
  TextColumn get ownerName => text().nullable()();
  TextColumn get titleUrdu => text().nullable()();
  TextColumn get titleHindi => text()();
  TextColumn get status => text().withDefault(const Constant('draft'))();
  IntColumn get totalPages => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get pendingSync => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@TableIndex(name: 'idx_pages_book_page_no', columns: {#bookId, #pageNumber})
@TableIndex(name: 'idx_pages_book_updated', columns: {#bookId, #updatedAt})
class BookPages extends Table {
  @override
  String get tableName => 'pages';

  TextColumn get id => text()();
  TextColumn get bookId =>
      text().references(Books, #id, onDelete: KeyAction.cascade)();
  IntColumn get pageNumber => integer()();
  TextColumn get linesJson => text()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get pendingSync => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
        {bookId, pageNumber},
      ];
}

@TableIndex(name: 'idx_word_meanings_search_key', columns: {#searchKey})
@TableIndex(name: 'idx_word_meanings_word', columns: {#word})
@TableIndex(name: 'idx_word_meanings_updated', columns: {#updatedAt})
class WordMeanings extends Table {
  TextColumn get id => text()();
  TextColumn get word => text()();
  TextColumn get searchKey => text().unique()();
  BoolColumn get isPhrase => boolean().withDefault(const Constant(false))();
  TextColumn get relatedWordsJson => text()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get pendingSync => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class ReadingProgress extends Table {
  TextColumn get bookId =>
      text().references(Books, #id, onDelete: KeyAction.cascade)();
  IntColumn get lastPageNumber => integer().withDefault(const Constant(1))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {bookId};
}

class SyncMetadata extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

class PageSummary {
  const PageSummary({
    required this.id,
    required this.pageNumber,
    required this.lineCount,
    required this.previewHindi,
    required this.previewUrdu,
    required this.updatedAt,
    required this.pendingSync,
  });

  final String id;
  final int pageNumber;
  final int lineCount;
  final String previewHindi;
  final String previewUrdu;
  final DateTime updatedAt;
  final bool pendingSync;
}

@DriftDatabase(
  tables: [
    Books,
    BookPages,
    WordMeanings,
    ReadingProgress,
    SyncMetadata,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  static const _uuid = Uuid();

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await customStatement('PRAGMA foreign_keys = ON;');
            await m.addColumn(books, books.ownerName);
            await customStatement(
              "DELETE FROM books WHERE id = '00000000-0000-4000-8000-000000000001' OR owner_id = 'offline-sample';",
            );
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON;');
          await customStatement(
            "DELETE FROM books WHERE id = '00000000-0000-4000-8000-000000000001' OR owner_id = 'offline-sample';",
          );
        },
      );

  // ---------------------------------------------------------------------------
  // Books Queries
  // ---------------------------------------------------------------------------

  Stream<List<BookModel>> watchPublishedBooks() {
    final query = customSelect(
      '''
      SELECT b.*,
        (SELECT COUNT(*) FROM pages p WHERE p.book_id = b.id) AS cached_pages_count,
        COALESCE((SELECT rp.last_page_number FROM reading_progress rp WHERE rp.book_id = b.id), 0) AS last_read_page
      FROM books b
      WHERE b.status = 'published'
      ORDER BY b.updated_at DESC
      ''',
      readsFrom: {books, bookPages, readingProgress},
    );
    return query.watch().map((rows) => rows.map(_mapBookRow).toList());
  }

  Stream<List<BookModel>> watchBooksByOwner(String ownerId) {
    final query = customSelect(
      '''
      SELECT b.*,
        (SELECT COUNT(*) FROM pages p WHERE p.book_id = b.id) AS cached_pages_count,
        COALESCE((SELECT rp.last_page_number FROM reading_progress rp WHERE rp.book_id = b.id), 0) AS last_read_page
      FROM books b
      WHERE b.owner_id = ?
      ORDER BY b.updated_at DESC
      ''',
      variables: [Variable.withString(ownerId)],
      readsFrom: {books, bookPages, readingProgress},
    );
    return query.watch().map((rows) => rows.map(_mapBookRow).toList());
  }

  Stream<BookModel?> watchBookById(String bookId) {
    final query = customSelect(
      '''
      SELECT b.*,
        (SELECT COUNT(*) FROM pages p WHERE p.book_id = b.id) AS cached_pages_count,
        COALESCE((SELECT rp.last_page_number FROM reading_progress rp WHERE rp.book_id = b.id), 0) AS last_read_page
      FROM books b
      WHERE b.id = ?
      LIMIT 1
      ''',
      variables: [Variable.withString(bookId)],
      readsFrom: {books, bookPages, readingProgress},
    );
    return query.watchSingleOrNull().map(
          (row) => row == null ? null : _mapBookRow(row),
        );
  }

  Future<BookModel?> getBookById(String bookId) async {
    final row = await customSelect(
      '''
      SELECT b.*,
        (SELECT COUNT(*) FROM pages p WHERE p.book_id = b.id) AS cached_pages_count,
        COALESCE((SELECT rp.last_page_number FROM reading_progress rp WHERE rp.book_id = b.id), 0) AS last_read_page
      FROM books b
      WHERE b.id = ?
      LIMIT 1
      ''',
      variables: [Variable.withString(bookId)],
    ).getSingleOrNull();
    return row == null ? null : _mapBookRow(row);
  }

  BookModel _mapBookRow(QueryRow row) {
    return BookModel(
      id: row.read<String>('id'),
      ownerId: row.read<String>('owner_id'),
      ownerName: row.readNullable<String>('owner_name'),
      titleUrdu: row.readNullable<String>('title_urdu'),
      titleHindi: row.read<String>('title_hindi'),
      status: BookStatus.fromString(row.read<String>('status')),
      totalPages: row.read<int>('total_pages'),
      createdAt: row.read<DateTime>('created_at'),
      updatedAt: row.read<DateTime>('updated_at'),
      cachedPagesCount: row.read<int>('cached_pages_count'),
      lastReadPage: row.read<int>('last_read_page'),
      pendingSync: row.read<bool>('pending_sync'),
    );
  }

  Future<void> upsertBooks(List<BooksCompanion> companions) async {
    if (companions.isEmpty) return;
    await batch((b) {
      b.insertAllOnConflictUpdate(books, companions);
    });
  }

  /// Removes locally cached published books that are no longer published/visible
  /// remotely (only removes non-pending rows not belonging to [currentUserId]).
  Future<void> reconcilePublishedBooks(
    Set<String> remotePublishedIds, {
    String? currentUserId,
  }) async {
    final localPublished = await (select(books)
          ..where((t) => t.status.equals('published') & t.pendingSync.equals(false)))
        .get();
    final toDelete = localPublished
        .where(
          (b) =>
              !remotePublishedIds.contains(b.id) &&
              (currentUserId == null || b.ownerId != currentUserId),
        )
        .map((b) => b.id)
        .toList();
    if (toDelete.isEmpty) return;
    await transaction(() async {
      await (delete(books)..where((t) => t.id.isIn(toDelete))).go();
      final metaKeys = toDelete.map((id) => 'book_pages_sync_$id').toList();
      await (delete(syncMetadata)..where((t) => t.key.isIn(metaKeys))).go();
    });
  }

  Future<void> reconcileOwnerBooks(
    String ownerId,
    Set<String> remoteOwnerIds,
  ) async {
    final localOwned = await (select(books)
          ..where(
            (t) => t.ownerId.equals(ownerId) & t.pendingSync.equals(false),
          ))
        .get();
    final toDelete = localOwned
        .where((b) => !remoteOwnerIds.contains(b.id))
        .map((b) => b.id)
        .toList();
    if (toDelete.isEmpty) return;
    await transaction(() async {
      await (delete(books)..where((t) => t.id.isIn(toDelete))).go();
      final metaKeys = toDelete.map((id) => 'book_pages_sync_$id').toList();
      await (delete(syncMetadata)..where((t) => t.key.isIn(metaKeys))).go();
    });
  }

  Future<void> deleteBookById(String bookId) async {
    await transaction(() async {
      await (delete(books)..where((t) => t.id.equals(bookId))).go();
      await (delete(syncMetadata)
            ..where((t) => t.key.equals('book_pages_sync_$bookId')))
          .go();
    });
  }

  // ---------------------------------------------------------------------------
  // Pages Queries
  // ---------------------------------------------------------------------------

  Future<int> getMaxPageNumberForBook(String bookId) async {
    final row = await customSelect(
      'SELECT COALESCE(MAX(page_number), 0) AS max_page FROM pages WHERE book_id = ?',
      variables: [Variable.withString(bookId)],
    ).getSingle();
    return row.read<int>('max_page');
  }

  Future<int> getCachedPagesCount(String bookId) async {
    final row = await customSelect(
      'SELECT COUNT(*) AS cnt FROM pages WHERE book_id = ?',
      variables: [Variable.withString(bookId)],
    ).getSingle();
    return row.read<int>('cnt');
  }

  Future<List<int>> getOrderedPageNumbers(String bookId) async {
    final rows = await customSelect(
      'SELECT page_number FROM pages WHERE book_id = ? ORDER BY page_number ASC',
      variables: [Variable.withString(bookId)],
    ).get();
    return rows.map((r) => r.read<int>('page_number')).toList();
  }

  Stream<List<PageSummary>> watchPageSummaries(String bookId) {
    final query = (select(bookPages)
          ..where((t) => t.bookId.equals(bookId))
          ..orderBy([(t) => OrderingTerm.asc(t.pageNumber)]))
        .watch();
    return query.map((rows) {
      return rows.map((row) {
        final lines = _decodeLines(row.linesJson);
        return PageSummary(
          id: row.id,
          pageNumber: row.pageNumber,
          lineCount: lines.length,
          previewHindi: lines.isNotEmpty ? lines.first.hindi : '',
          previewUrdu: lines.isNotEmpty ? lines.first.urdu : '',
          updatedAt: row.updatedAt,
          pendingSync: row.pendingSync,
        );
      }).toList();
    });
  }

  Future<BookPageModel?> getPageByNumber(String bookId, int pageNumber) async {
    final row = await (select(bookPages)
          ..where(
            (t) => t.bookId.equals(bookId) & t.pageNumber.equals(pageNumber),
          )
          ..limit(1))
        .getSingleOrNull();
    if (row == null) return null;
    return BookPageModel(
      id: row.id,
      bookId: row.bookId,
      pageNumber: row.pageNumber,
      lines: _decodeLines(row.linesJson),
      updatedAt: row.updatedAt,
      pendingSync: row.pendingSync,
    );
  }

  Future<BookPageModel?> getPageByIndex(String bookId, int zeroBasedIndex) async {
    final rows = await (select(bookPages)
          ..where((t) => t.bookId.equals(bookId))
          ..orderBy([(t) => OrderingTerm.asc(t.pageNumber)])
          ..limit(1, offset: zeroBasedIndex))
        .get();
    if (rows.isEmpty) return null;
    final row = rows.first;
    return BookPageModel(
      id: row.id,
      bookId: row.bookId,
      pageNumber: row.pageNumber,
      lines: _decodeLines(row.linesJson),
      updatedAt: row.updatedAt,
      pendingSync: row.pendingSync,
    );
  }

  Future<void> upsertBookPages(
    String bookId,
    List<BookPageModel> pages, {
    bool updateBookTotalLocally = false,
  }) async {
    if (pages.isEmpty) return;
    await transaction(() async {
      for (final page in pages) {
        final existing = await (select(bookPages)
              ..where(
                (t) =>
                    t.bookId.equals(bookId) &
                    t.pageNumber.equals(page.pageNumber),
              ))
            .getSingleOrNull();
        final encodedLines =
            jsonEncode(page.lines.map((l) => l.toJson()).toList());
        if (existing != null) {
          await (update(bookPages)..where((t) => t.id.equals(existing.id)))
              .write(
            BookPagesCompanion(
              linesJson: Value(encodedLines),
              updatedAt: Value(page.updatedAt),
              pendingSync: Value(page.pendingSync),
            ),
          );
        } else {
          await into(bookPages).insert(
            BookPagesCompanion.insert(
              id: page.id,
              bookId: bookId,
              pageNumber: page.pageNumber,
              linesJson: encodedLines,
              updatedAt: page.updatedAt,
              pendingSync: Value(page.pendingSync),
            ),
          );
        }
      }

      if (updateBookTotalLocally) {
        final count = await getCachedPagesCount(bookId);
        await (update(books)..where((t) => t.id.equals(bookId))).write(
          BooksCompanion(
            totalPages: Value(count),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
      }
    });
  }

  Future<int> pruneDeletedPages(
    String bookId,
    Set<int> validPageNumbers,
  ) async {
    final existing = await (select(bookPages)
          ..where((t) => t.bookId.equals(bookId) & t.pendingSync.equals(false)))
        .get();
    final toDelete = existing
        .where((p) => !validPageNumbers.contains(p.pageNumber))
        .map((p) => p.id)
        .toList();
    if (toDelete.isEmpty) return 0;
    await (delete(bookPages)..where((t) => t.id.isIn(toDelete))).go();
    return toDelete.length;
  }

  Future<void> deletePageById(String pageId, String bookId) async {
    await transaction(() async {
      await (delete(bookPages)..where((t) => t.id.equals(pageId))).go();
      final count = await getCachedPagesCount(bookId);
      await (update(books)..where((t) => t.id.equals(bookId))).write(
        BooksCompanion(
          totalPages: Value(count),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
    });
  }

  List<BookLine> _decodeLines(String linesJson) {
    final decoded = jsonDecode(linesJson) as List<dynamic>;
    final lines = decoded
        .map((item) => BookLine.fromJson(item as Map<String, dynamic>))
        .toList();
    lines.sort((a, b) => a.lineNo.compareTo(b.lineNo));
    return lines;
  }

  // ---------------------------------------------------------------------------
  // Reading Progress & Sync Metadata
  // ---------------------------------------------------------------------------

  Future<void> saveReadingProgress(String bookId, int pageNumber) async {
    await into(readingProgress).insertOnConflictUpdate(
      ReadingProgressCompanion.insert(
        bookId: bookId,
        lastPageNumber: Value(pageNumber < 1 ? 1 : pageNumber),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<int> getReadingProgress(String bookId) async {
    final row = await (select(readingProgress)
          ..where((t) => t.bookId.equals(bookId))
          ..limit(1))
        .getSingleOrNull();
    return row?.lastPageNumber ?? 1;
  }

  Future<String?> getSyncMetadata(String key) async {
    final row = await (select(syncMetadata)
          ..where((t) => t.key.equals(key))
          ..limit(1))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> setSyncMetadata(String key, String value) async {
    await into(syncMetadata).insertOnConflictUpdate(
      SyncMetadataCompanion.insert(key: key, value: value),
    );
  }

  // ---------------------------------------------------------------------------
  // Centralized Glossary (Indexed Offline Word Meanings + 3-Level Lookup)
  // ---------------------------------------------------------------------------

  /// Performs the 3-level offline lookup pipeline in <1ms using indexed SQLite:
  /// 1. 2-word phrase check: `current + next`, then `prev + current`
  /// 2. Exact single word match
  /// 3. Normalized single word match (punctuation & nukta stripped)
  Future<WordLookupResult> lookupWord3Level({
    required String currentToken,
    String? prevToken,
    String? nextToken,
  }) async {
    final cleanCurrent = HindiWordNormalizer.cleanDisplayToken(currentToken);
    if (cleanCurrent.isEmpty) {
      return WordLookupResult(queriedWord: currentToken);
    }

    final cleanPrev =
        prevToken == null ? '' : HindiWordNormalizer.cleanDisplayToken(prevToken);
    final cleanNext =
        nextToken == null ? '' : HindiWordNormalizer.cleanDisplayToken(nextToken);

    final phraseForward =
        cleanNext.isNotEmpty ? '$cleanCurrent $cleanNext' : null;
    final phraseBackward =
        cleanPrev.isNotEmpty ? '$cleanPrev $cleanCurrent' : null;

    final phraseForwardKey = phraseForward == null
        ? null
        : HindiWordNormalizer.normalizeToSearchKey(phraseForward);
    final phraseBackwardKey = phraseBackward == null
        ? null
        : HindiWordNormalizer.normalizeToSearchKey(phraseBackward);
    final singleKey = HindiWordNormalizer.normalizeToSearchKey(cleanCurrent);

    final wordCandidates = <String>{
      cleanCurrent,
      ?phraseForward,
      ?phraseBackward,
    }.toList();

    final keyCandidates = <String>{
      if (singleKey.isNotEmpty) singleKey,
      if (phraseForwardKey != null && phraseForwardKey.isNotEmpty)
        phraseForwardKey,
      if (phraseBackwardKey != null && phraseBackwardKey.isNotEmpty)
        phraseBackwardKey,
    }.toList();

    final rows = await (select(wordMeanings)
          ..where(
            (t) => t.word.isIn(wordCandidates) | t.searchKey.isIn(keyCandidates),
          ))
        .get();

    final byExactWord = <String, WordMeaningModel>{};
    final bySearchKey = <String, WordMeaningModel>{};
    for (final row in rows) {
      final model = _mapWordRow(row);
      byExactWord[model.word] = model;
      bySearchKey[model.searchKey] = model;
    }

    // Level 1: 2-word phrase checks (`current + next`, then `prev + current`)
    if (phraseForward != null && byExactWord.containsKey(phraseForward)) {
      return WordLookupResult(
        queriedWord: cleanCurrent,
        entry: byExactWord[phraseForward],
        matchLevel: WordMatchLevel.phraseExact,
      );
    }
    if (phraseForwardKey != null && bySearchKey.containsKey(phraseForwardKey)) {
      return WordLookupResult(
        queriedWord: cleanCurrent,
        entry: bySearchKey[phraseForwardKey],
        matchLevel: WordMatchLevel.phraseNormalized,
      );
    }
    if (phraseBackward != null && byExactWord.containsKey(phraseBackward)) {
      return WordLookupResult(
        queriedWord: cleanCurrent,
        entry: byExactWord[phraseBackward],
        matchLevel: WordMatchLevel.phraseExact,
      );
    }
    if (phraseBackwardKey != null &&
        bySearchKey.containsKey(phraseBackwardKey)) {
      return WordLookupResult(
        queriedWord: cleanCurrent,
        entry: bySearchKey[phraseBackwardKey],
        matchLevel: WordMatchLevel.phraseNormalized,
      );
    }

    // Level 2: Exact single word match
    if (byExactWord.containsKey(cleanCurrent)) {
      return WordLookupResult(
        queriedWord: cleanCurrent,
        entry: byExactWord[cleanCurrent],
        matchLevel: WordMatchLevel.wordExact,
      );
    }

    // Level 3: Normalized single word match
    if (singleKey.isNotEmpty && bySearchKey.containsKey(singleKey)) {
      return WordLookupResult(
        queriedWord: cleanCurrent,
        entry: bySearchKey[singleKey],
        matchLevel: WordMatchLevel.wordNormalized,
      );
    }

    return WordLookupResult(queriedWord: cleanCurrent);
  }

  /// Batch-checks all single words and adjacent 2-word pairs on a page using
  /// indexed `search_key` queries so glossary hint underlines render fast.
  Future<Set<String>> findExistingSearchKeysForLines(
    List<BookLine> lines,
  ) async {
    final keys = <String>{};
    for (final line in lines) {
      final tokens = HindiWordNormalizer.tokenizeLine(line.hindi);
      for (var i = 0; i < tokens.length; i++) {
        final current = HindiWordNormalizer.cleanDisplayToken(tokens[i]);
        final singleKey = HindiWordNormalizer.normalizeToSearchKey(current);
        if (singleKey.isNotEmpty) {
          keys.add(singleKey);
        }
        if (i + 1 < tokens.length) {
          final next = HindiWordNormalizer.cleanDisplayToken(tokens[i + 1]);
          if (current.isNotEmpty && next.isNotEmpty) {
            final phraseKey =
                HindiWordNormalizer.normalizeToSearchKey('$current $next');
            if (phraseKey.isNotEmpty) {
              keys.add(phraseKey);
            }
          }
        }
      }
    }

    if (keys.isEmpty) return const {};

    final matched = <String>{};
    final keyList = keys.toList();
    const chunkSize = 400;
    for (var start = 0; start < keyList.length; start += chunkSize) {
      final end = (start + chunkSize > keyList.length)
          ? keyList.length
          : start + chunkSize;
      final chunk = keyList.sublist(start, end);
      final rows = await (select(wordMeanings)
            ..where((t) => t.searchKey.isIn(chunk)))
          .get();
      for (final row in rows) {
        matched.add(row.searchKey);
      }
    }
    return matched;
  }

  Future<WordMeaningModel> upsertSingleWordMeaning({
    required String word,
    required List<String> relatedWords,
    String? id,
    DateTime? updatedAt,
    bool pendingSync = false,
  }) async {
    final displayWord = HindiWordNormalizer.cleanDisplayToken(word);
    final searchKey = HindiWordNormalizer.normalizeToSearchKey(displayWord);
    final isPhrase = HindiWordNormalizer.isPhrase(displayWord);
    final now = updatedAt ?? DateTime.now().toUtc();

    return transaction(() async {
      final existing = await (select(wordMeanings)
            ..where((t) => t.searchKey.equals(searchKey))
            ..limit(1))
          .getSingleOrNull();
      final existingRelated = existing == null
          ? const <String>[]
          : _decodeStringList(existing.relatedWordsJson);
      final merged = HindiWordNormalizer.mergeRelatedWords(
        existingRelated,
        relatedWords,
      );
      final targetId = existing?.id ?? id ?? _uuid.v4();
      final mergedPhrase = (existing?.isPhrase ?? false) || isPhrase;
      final effectiveWord =
          (existing != null && existing.word.trim().isNotEmpty)
              ? existing.word
              : displayWord;

      await into(wordMeanings).insertOnConflictUpdate(
        WordMeaningsCompanion.insert(
          id: targetId,
          word: effectiveWord,
          searchKey: searchKey,
          isPhrase: Value(mergedPhrase),
          relatedWordsJson: jsonEncode(merged),
          updatedAt: now,
          pendingSync: Value(pendingSync),
        ),
      );

      return WordMeaningModel(
        id: targetId,
        word: effectiveWord,
        searchKey: searchKey,
        isPhrase: mergedPhrase,
        relatedWords: merged,
        updatedAt: now,
        pendingSync: pendingSync,
      );
    });
  }

  Future<void> upsertWordMeaningsBatch(
    List<WordMeaningModel> items, {
    bool mergeExisting = true,
  }) async {
    if (items.isEmpty) return;
    await transaction(() async {
      final keys = items.map((e) => e.searchKey).toSet().toList();
      final existingMap = <String, WordMeaning>{};
      const chunkSize = 400;
      for (var i = 0; i < keys.length; i += chunkSize) {
        final chunk = keys.sublist(
          i,
          i + chunkSize > keys.length ? keys.length : i + chunkSize,
        );
        final rows = await (select(wordMeanings)
              ..where((t) => t.searchKey.isIn(chunk)))
            .get();
        for (final row in rows) {
          existingMap[row.searchKey] = row;
        }
      }

      final companions = <WordMeaningsCompanion>[];
      for (final item in items) {
        final existing = existingMap[item.searchKey];
        final existingRelated = existing == null
            ? const <String>[]
            : _decodeStringList(existing.relatedWordsJson);
        final mergedRelated = mergeExisting
            ? HindiWordNormalizer.mergeRelatedWords(
                existingRelated,
                item.relatedWords,
              )
            : HindiWordNormalizer.mergeRelatedWords(
                const [],
                item.relatedWords,
              );

        companions.add(
          WordMeaningsCompanion.insert(
            id: existing?.id ?? item.id,
            word: item.word,
            searchKey: item.searchKey,
            isPhrase: Value((existing?.isPhrase ?? false) || item.isPhrase),
            relatedWordsJson: jsonEncode(mergedRelated),
            updatedAt: item.updatedAt,
            pendingSync: Value(item.pendingSync),
          ),
        );
      }

      await batch((b) {
        b.insertAllOnConflictUpdate(wordMeanings, companions);
      });
    });
  }

  Future<List<WordMeaningModel>> getPendingGlossaryEntries() async {
    final rows = await (select(wordMeanings)
          ..where((t) => t.pendingSync.equals(true)))
        .get();
    return rows.map(_mapWordRow).toList();
  }

  Stream<int> watchGlossaryCount() {
    return customSelect(
      'SELECT COUNT(*) AS cnt FROM word_meanings',
      readsFrom: {wordMeanings},
    ).watchSingle().map((row) => row.read<int>('cnt'));
  }

  Future<int> getGlossaryCount() async {
    final row =
        await customSelect('SELECT COUNT(*) AS cnt FROM word_meanings').getSingle();
    return row.read<int>('cnt');
  }

  Stream<List<WordMeaningModel>> watchGlossarySearch(String query) {
    final normalized = HindiWordNormalizer.normalizeToSearchKey(query);
    if (normalized.isEmpty) {
      return (select(wordMeanings)
            ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
            ..limit(100))
          .watch()
          .map((rows) => rows.map(_mapWordRow).toList());
    }
    return (select(wordMeanings)
          ..where(
            (t) =>
                t.searchKey.contains(normalized) | t.word.contains(query.trim()),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.word)])
          ..limit(100))
        .watch()
        .map((rows) => rows.map(_mapWordRow).toList());
  }

  WordMeaningModel _mapWordRow(WordMeaning row) {
    return WordMeaningModel(
      id: row.id,
      word: row.word,
      searchKey: row.searchKey,
      isPhrase: row.isPhrase,
      relatedWords: _decodeStringList(row.relatedWordsJson),
      updatedAt: row.updatedAt,
      pendingSync: row.pendingSync,
    );
  }

  List<String> _decodeStringList(String rawJson) {
    final list = jsonDecode(rawJson) as List<dynamic>;
    return list.map((e) => e.toString()).toList();
  }
}
