import 'package:drift/drift.dart';
import 'package:msm_books/core/utils/hindi_word_normalizer.dart';
import 'package:msm_books/core/utils/json_import_validator.dart';
import 'package:msm_books/data/local/app_database.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/data/models/page_model.dart';
import 'package:msm_books/data/models/word_meaning_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class UploadProgress {
  const UploadProgress({
    required this.fraction,
    required this.stage,
    required this.detail,
  });

  final double fraction;
  final String stage;
  final String detail;
}

class SyncSummary {
  const SyncSummary({
    required this.booksSynced,
    required this.pagesSynced,
    required this.glossarySynced,
  });

  final int booksSynced;
  final int pagesSynced;
  final int glossarySynced;
}

class ImportResult {
  const ImportResult({
    required this.pagesImported,
    required this.glossaryMerged,
    required this.syncedToCloud,
  });

  final int pagesImported;
  final int glossaryMerged;
  final bool syncedToCloud;
}

class SupabaseSyncService {
  SupabaseSyncService(this._db, this._client);

  final AppDatabase _db;
  final SupabaseClient? _client;

  static const _glossaryLastSyncKey = 'glossary_last_sync';
  static String _bookPagesSyncKey(String bookId) => 'book_pages_sync_$bookId';

  bool get isCloudEnabled => _client != null;

  // ---------------------------------------------------------------------------
  // Offline-First Incremental Sync
  // ---------------------------------------------------------------------------

  Future<SyncSummary> syncAll({bool syncMissingBookPages = false}) async {
    final client = _client;
    if (client == null) {
      return const SyncSummary(
        booksSynced: 0,
        pagesSynced: 0,
        glossarySynced: 0,
      );
    }

    final booksCount = await syncBooks();
    final glossaryCount = await syncGlossary();

    var pagesCount = 0;
    if (syncMissingBookPages) {
      final userId = client.auth.currentUser?.id;
      final published = await _db.watchPublishedBooks().first;
      final targetIds = <String>{
        for (final b in published) b.id,
      };
      if (userId != null) {
        final owned = await _db.watchBooksByOwner(userId).first;
        targetIds.addAll(owned.map((b) => b.id));
      }
      for (final id in targetIds) {
        pagesCount += await syncBookPages(id);
      }
    }

    return SyncSummary(
      booksSynced: booksCount,
      pagesSynced: pagesCount,
      glossarySynced: glossaryCount,
    );
  }

  Future<int> syncBooks() async {
    final client = _client;
    if (client == null) return 0;

    final rows = await client
        .from('books')
        .select(
          'id, owner_id, owner_name, title_urdu, title_hindi, status, total_pages, created_at, updated_at',
        )
        .order('updated_at', ascending: false);

    final list = rows as List<dynamic>;
    final companions = <BooksCompanion>[];
    final publishedIds = <String>{};
    final ownedIds = <String>{};
    final currentUserId = client.auth.currentUser?.id;

    for (final raw in list) {
      final map = raw as Map<String, dynamic>;
      final id = map['id'] as String;
      final ownerId = map['owner_id'] as String;
      final status = map['status'] as String;
      if (status == 'published') {
        publishedIds.add(id);
      }
      if (currentUserId != null && ownerId == currentUserId) {
        ownedIds.add(id);
      }
      companions.add(_bookCompanionFromMap(map));
    }

    await _db.upsertBooks(companions);
    await _db.reconcilePublishedBooks(
      publishedIds,
      currentUserId: currentUserId,
    );
    if (currentUserId != null) {
      await _db.reconcileOwnerBooks(currentUserId, ownedIds);
    }

    return companions.length;
  }

  /// Incrementally downloads only pages added or updated since the last sync
  /// checkpoint for [bookId], and prunes deleted pages if total count diverges.
  Future<int> syncBookPages(
    String bookId, {
    int? expectedRemoteTotalPages,
  }) async {
    final client = _client;
    if (client == null) return 0;

    final lastSyncStr = await _db.getSyncMetadata(_bookPagesSyncKey(bookId));
    var totalSynced = 0;
    DateTime? newestUpdatedAt =
        lastSyncStr != null ? DateTime.tryParse(lastSyncStr)?.toUtc() : null;

    const batchSize = 150;
    var offset = 0;

    while (true) {
      var query = client
          .from('pages')
          .select('id, book_id, page_number, lines, updated_at')
          .eq('book_id', bookId);

      if (lastSyncStr != null && lastSyncStr.isNotEmpty) {
        query = query.gte('updated_at', lastSyncStr);
      }

      final rows = await query
          .order('updated_at', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + batchSize - 1);

      final list = rows as List<dynamic>;
      if (list.isEmpty) break;

      final parsed = <BookPageModel>[];
      for (final raw in list) {
        final map = raw as Map<String, dynamic>;
        final updatedAt = DateTime.parse(map['updated_at'] as String).toUtc();
        if (newestUpdatedAt == null || updatedAt.isAfter(newestUpdatedAt)) {
          newestUpdatedAt = updatedAt;
        }
        final rawLines = map['lines'] as List<dynamic>;
        final lines = rawLines
            .map((item) => BookLine.fromJson(item as Map<String, dynamic>))
            .toList();
        parsed.add(
          BookPageModel(
            id: map['id'] as String,
            bookId: map['book_id'] as String,
            pageNumber: (map['page_number'] as num).toInt(),
            lines: lines,
            updatedAt: updatedAt,
            pendingSync: false,
          ),
        );
      }

      await _db.upsertBookPages(bookId, parsed);
      totalSynced += parsed.length;

      if (list.length < batchSize) break;
      offset += batchSize;
    }

    if (newestUpdatedAt != null) {
      await _db.setSyncMetadata(
        _bookPagesSyncKey(bookId),
        newestUpdatedAt.toIso8601String(),
      );
    }

    var remoteTotal = expectedRemoteTotalPages;
    if (remoteTotal == null) {
      final remoteBook = await client
          .from('books')
          .select(
            'id, owner_id, owner_name, title_urdu, title_hindi, status, total_pages, created_at, updated_at',
          )
          .eq('id', bookId)
          .maybeSingle();
      if (remoteBook != null) {
        remoteTotal = (remoteBook['total_pages'] as num).toInt();
        await _db.upsertBooks([_bookCompanionFromMap(remoteBook)]);
      } else {
        remoteTotal = (await _db.getBookById(bookId))?.totalPages;
      }
    }

    var prunedCount = 0;
    if (remoteTotal != null) {
      final cachedCount = await _db.getCachedPagesCount(bookId);
      if (cachedCount != remoteTotal) {
        final pageNoRows = await client
            .from('pages')
            .select('page_number')
            .eq('book_id', bookId);
        final validNumbers = (pageNoRows as List<dynamic>)
            .map((r) => ((r as Map<String, dynamic>)['page_number'] as num).toInt())
            .toSet();
        prunedCount = await _db.pruneDeletedPages(bookId, validNumbers);
      }
    }

    return totalSynced + prunedCount;
  }

  /// Incrementally pulls updated `word_meanings` entries since last sync,
  /// after pushing any pending local additions when signed in.
  Future<int> syncGlossary() async {
    final client = _client;
    if (client == null) return 0;

    if (client.auth.currentUser != null) {
      final pending = await _db.getPendingGlossaryEntries();
      if (pending.isNotEmpty) {
        final entries = pending
            .map(
              (e) => {
                'word': e.word,
                'search_key': e.searchKey,
                'is_phrase': e.isPhrase,
                'related_words': e.relatedWords,
              },
            )
            .toList();
        await client.rpc('upsert_word_meanings', params: {'entries': entries});
        await _db.upsertWordMeaningsBatch(
          pending
              .map(
                (e) => WordMeaningModel(
                  id: e.id,
                  word: e.word,
                  searchKey: e.searchKey,
                  isPhrase: e.isPhrase,
                  relatedWords: e.relatedWords,
                  updatedAt: e.updatedAt,
                  pendingSync: false,
                ),
              )
              .toList(),
          mergeExisting: false,
        );
      }
    }

    final lastSyncStr = await _db.getSyncMetadata(_glossaryLastSyncKey);
    DateTime? newestUpdatedAt =
        lastSyncStr != null ? DateTime.tryParse(lastSyncStr)?.toUtc() : null;
    var totalSynced = 0;

    const batchSize = 500;
    var offset = 0;

    while (true) {
      var query = client
          .from('word_meanings')
          .select('id, word, search_key, is_phrase, related_words, updated_at');

      if (lastSyncStr != null && lastSyncStr.isNotEmpty) {
        query = query.gte('updated_at', lastSyncStr);
      }

      final rows = await query
          .order('updated_at', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + batchSize - 1);

      final list = rows as List<dynamic>;
      if (list.isEmpty) break;

      final models = <WordMeaningModel>[];
      for (final raw in list) {
        final map = raw as Map<String, dynamic>;
        final updatedAt = DateTime.parse(map['updated_at'] as String).toUtc();
        if (newestUpdatedAt == null || updatedAt.isAfter(newestUpdatedAt)) {
          newestUpdatedAt = updatedAt;
        }
        final related = (map['related_words'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList();
        models.add(
          WordMeaningModel(
            id: map['id'] as String,
            word: map['word'] as String,
            searchKey: map['search_key'] as String,
            isPhrase: (map['is_phrase'] as bool?) ?? false,
            relatedWords: related,
            updatedAt: updatedAt,
            pendingSync: false,
          ),
        );
      }

      await _db.upsertWordMeaningsBatch(models, mergeExisting: false);
      totalSynced += models.length;

      if (list.length < batchSize) break;
      offset += batchSize;
    }

    if (newestUpdatedAt != null) {
      await _db.setSyncMetadata(
        _glossaryLastSyncKey,
        newestUpdatedAt.toIso8601String(),
      );
    }

    return totalSynced;
  }

  // ---------------------------------------------------------------------------
  // Creator Workspace CRUD
  // ---------------------------------------------------------------------------

  Future<BookModel> createBook({
    required String titleHindi,
    String? titleUrdu,
  }) async {
    final client = _requireAuthenticatedClient();
    final user = client.auth.currentUser!;
    final ownerName = _resolveUserDisplayName(user);
    final trimmedHindi = titleHindi.trim();
    final trimmedUrdu = titleUrdu?.trim();

    final inserted = await client
        .from('books')
        .insert({
          'owner_id': user.id,
          'owner_name': ?ownerName,
          'title_hindi': trimmedHindi,
          'title_urdu': (trimmedUrdu == null || trimmedUrdu.isEmpty)
              ? null
              : trimmedUrdu,
          'status': BookStatus.draft.value,
        })
        .select()
        .single();

    final companion = _bookCompanionFromMap(inserted);
    await _db.upsertBooks([companion]);
    return (await _db.getBookById(inserted['id'] as String))!;
  }

  Future<void> updateBookStatus({
    required String bookId,
    required BookStatus status,
  }) async {
    final client = _requireAuthenticatedClient();
    final updated = await client
        .from('books')
        .update({'status': status.value})
        .eq('id', bookId)
        .select()
        .single();
    await _db.upsertBooks([_bookCompanionFromMap(updated)]);
  }

  Future<void> updateBookMetadata({
    required String bookId,
    required String titleHindi,
    String? titleUrdu,
  }) async {
    final client = _requireAuthenticatedClient();
    final trimmedHindi = titleHindi.trim();
    final trimmedUrdu = titleUrdu?.trim();
    final updated = await client
        .from('books')
        .update({
          'title_hindi': trimmedHindi,
          'title_urdu': (trimmedUrdu == null || trimmedUrdu.isEmpty)
              ? null
              : trimmedUrdu,
        })
        .eq('id', bookId)
        .select()
        .single();
    await _db.upsertBooks([_bookCompanionFromMap(updated)]);
  }

  Future<void> deleteBook(String bookId) async {
    final client = _requireAuthenticatedClient();
    await client.from('books').delete().eq('id', bookId);
    await _db.deleteBookById(bookId);
  }

  Future<ImportResult> importPagesAndGlossary({
    required String bookId,
    required ValidatedImportPayload payload,
    void Function(UploadProgress progress)? onProgress,
  }) async {
    final client = _requireAuthenticatedClient();
    final totalPages = payload.pages.length;
    final totalGlossary = payload.glossary.length;

    onProgress?.call(
      UploadProgress(
        fraction: 0.05,
        stage: 'Preparing Upload',
        detail: '$totalPages pages & $totalGlossary glossary words',
      ),
    );

    const pageBatchSize = 15;
    final localPages = <BookPageModel>[];
    final pageBatches = (totalPages / pageBatchSize).ceil().clamp(1, 10000);
    for (var start = 0, batchIdx = 0;
        start < totalPages;
        start += pageBatchSize, batchIdx++) {
      final end = (start + pageBatchSize).clamp(0, totalPages);
      final chunk = payload.pages.sublist(start, end);
      onProgress?.call(
        UploadProgress(
          fraction: 0.12 + (0.48 * (batchIdx / pageBatches)),
          stage: 'Uploading Pages',
          detail:
              'Batch ${batchIdx + 1}/$pageBatches ($end of $totalPages pages)',
        ),
      );

      final pageRowsPayload = chunk
          .map(
            (p) => {
              'book_id': bookId,
              'page_number': p.pageNumber,
              'lines': p.lines.map((l) => l.toJson()).toList(),
            },
          )
          .toList();

      final upsertedPages = await client
          .from('pages')
          .upsert(pageRowsPayload, onConflict: 'book_id,page_number')
          .select();

      for (final raw in upsertedPages as List<dynamic>) {
        final map = raw as Map<String, dynamic>;
        final rawLines = map['lines'] as List<dynamic>;
        localPages.add(
          BookPageModel(
            id: map['id'] as String,
            bookId: map['book_id'] as String,
            pageNumber: (map['page_number'] as num).toInt(),
            lines: rawLines
                .map((e) => BookLine.fromJson(e as Map<String, dynamic>))
                .toList(),
            updatedAt: DateTime.parse(map['updated_at'] as String).toUtc(),
            pendingSync: false,
          ),
        );
      }
    }

    onProgress?.call(
      const UploadProgress(
        fraction: 0.68,
        stage: 'Saving Offline Cache',
        detail: 'Writing imported pages to SQLite...',
      ),
    );
    await _db.upsertBookPages(bookId, localPages);

    onProgress?.call(
      const UploadProgress(
        fraction: 0.76,
        stage: 'Updating Book Metadata',
        detail: 'Refreshing total page count from cloud...',
      ),
    );
    final refreshedBook =
        await client.from('books').select().eq('id', bookId).single();
    await _db.upsertBooks([_bookCompanionFromMap(refreshedBook)]);

    var glossaryMergedCount = 0;
    if (totalGlossary > 0) {
      const glossaryBatchSize = 50;
      final glossaryBatches = (totalGlossary / glossaryBatchSize).ceil();
      for (var start = 0, batchIdx = 0;
          start < totalGlossary;
          start += glossaryBatchSize, batchIdx++) {
        final end = (start + glossaryBatchSize).clamp(0, totalGlossary);
        final chunk = payload.glossary.sublist(start, end);
        onProgress?.call(
          UploadProgress(
            fraction: 0.80 + (0.16 * (batchIdx / glossaryBatches)),
            stage: 'Merging Glossary Words',
            detail:
                'Batch ${batchIdx + 1}/$glossaryBatches ($end of $totalGlossary words)',
          ),
        );

        final rpcEntries = chunk
            .map(
              (g) => {
                'word': g.word,
                'search_key': g.searchKey,
                'is_phrase': g.isPhrase,
                'related_words': g.relatedWords,
              },
            )
            .toList();
        final rpcRows = await client.rpc(
          'upsert_word_meanings',
          params: {'entries': rpcEntries},
        );
        final remoteGlossary = (rpcRows as List<dynamic>).map((raw) {
          final map = raw as Map<String, dynamic>;
          return WordMeaningModel(
            id: map['id'] as String,
            word: map['word'] as String,
            searchKey: map['search_key'] as String,
            isPhrase: (map['is_phrase'] as bool?) ?? false,
            relatedWords: (map['related_words'] as List<dynamic>? ?? const [])
                .map((e) => e.toString())
                .toList(),
            updatedAt: DateTime.parse(map['updated_at'] as String).toUtc(),
            pendingSync: false,
          );
        }).toList();
        await _db.upsertWordMeaningsBatch(remoteGlossary, mergeExisting: false);
        glossaryMergedCount += remoteGlossary.length;
      }
    }

    onProgress?.call(
      UploadProgress(
        fraction: 1.0,
        stage: 'Upload Complete',
        detail:
            'Saved ${localPages.length} pages & $glossaryMergedCount glossary words',
      ),
    );

    return ImportResult(
      pagesImported: localPages.length,
      glossaryMerged: glossaryMergedCount,
      syncedToCloud: true,
    );
  }

  Future<void> deletePage({
    required String bookId,
    required String pageId,
  }) async {
    final client = _requireAuthenticatedClient();
    await client.from('pages').delete().eq('id', pageId);
    final refreshedBook =
        await client.from('books').select().eq('id', bookId).single();
    await _db.upsertBooks([_bookCompanionFromMap(refreshedBook)]);
    await _db.deletePageById(pageId, bookId);
  }

  // ---------------------------------------------------------------------------
  // Reader Glossary Save + Offline Sample Book Loader
  // ---------------------------------------------------------------------------

  /// Saves a word and its related Hindi words into the local SQLite database
  /// immediately (<1ms) and upserts/merges to Supabase when signed in.
  Future<({WordMeaningModel model, bool syncedToCloud})>
      saveWordMeaningFromReader({
    required String word,
    required List<String> relatedWords,
  }) async {
    final cleanWord = HindiWordNormalizer.cleanDisplayToken(word);
    final searchKey = HindiWordNormalizer.normalizeToSearchKey(cleanWord);
    if (cleanWord.isEmpty || searchKey.isEmpty) {
      throw ArgumentError('Word cannot be empty.');
    }

    final savedLocal = await _db.upsertSingleWordMeaning(
      word: cleanWord,
      relatedWords: relatedWords,
      pendingSync: true,
    );

    final client = _client;
    if (client == null || client.auth.currentUser == null) {
      return (model: savedLocal, syncedToCloud: false);
    }

    try {
      final rows = await client.rpc(
        'upsert_word_meanings',
        params: {
          'entries': [
            {
              'word': savedLocal.word,
              'search_key': savedLocal.searchKey,
              'is_phrase': savedLocal.isPhrase,
              'related_words': savedLocal.relatedWords,
            },
          ],
        },
      );
      final list = rows as List<dynamic>;
      if (list.isNotEmpty) {
        final map = list.first as Map<String, dynamic>;
        final syncedModel = WordMeaningModel(
          id: map['id'] as String,
          word: map['word'] as String,
          searchKey: map['search_key'] as String,
          isPhrase: (map['is_phrase'] as bool?) ?? false,
          relatedWords: (map['related_words'] as List<dynamic>? ?? const [])
              .map((e) => e.toString())
              .toList(),
          updatedAt: DateTime.parse(map['updated_at'] as String).toUtc(),
          pendingSync: false,
        );
        await _db.upsertWordMeaningsBatch([syncedModel], mergeExisting: false);
        return (model: syncedModel, syncedToCloud: true);
      }
      return (model: savedLocal, syncedToCloud: false);
    } catch (_) {
      return (model: savedLocal, syncedToCloud: false);
    }
  }

  SupabaseClient _requireAuthenticatedClient() {
    final client = _client;
    if (client == null) {
      throw StateError(
        'Cloud sync is not configured in this build.',
      );
    }
    if (client.auth.currentUser == null) {
      throw StateError('Please sign in with Google first.');
    }
    return client;
  }

  BooksCompanion _bookCompanionFromMap(Map<String, dynamic> map) {
    return BooksCompanion.insert(
      id: map['id'] as String,
      ownerId: map['owner_id'] as String,
      ownerName: Value(_cleanOptionalText(map['owner_name'] as String?)),
      titleUrdu: Value(map['title_urdu'] as String?),
      titleHindi: map['title_hindi'] as String,
      status: Value(map['status'] as String),
      totalPages: Value((map['total_pages'] as num).toInt()),
      createdAt: DateTime.parse(map['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(map['updated_at'] as String).toUtc(),
      pendingSync: const Value(false),
    );
  }

  String? _resolveUserDisplayName(User user) {
    final fullName = _cleanOptionalText(
      user.userMetadata?['full_name'] as String?,
    );
    if (fullName != null) return fullName;

    final name = _cleanOptionalText(user.userMetadata?['name'] as String?);
    if (name != null) return name;

    final emailPrefix = user.email?.split('@').first;
    return _cleanOptionalText(emailPrefix);
  }

  String? _cleanOptionalText(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }
}
