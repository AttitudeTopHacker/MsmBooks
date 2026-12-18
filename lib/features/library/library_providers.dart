import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/data/models/word_meaning_model.dart';
import 'package:msm_books/features/auth/auth_providers.dart';

final publishedBooksProvider = StreamProvider<List<BookModel>>((ref) {
  return ref.watch(appDatabaseProvider).watchPublishedBooks();
});

final librarySearchQueryProvider = StateProvider<String>((ref) => '');

final glossaryCountProvider = FutureProvider<int>((ref) {
  return ref.watch(appDatabaseProvider).getGlossaryCount();
});

final glossarySearchProvider =
    StreamProvider.family<List<WordMeaningModel>, String>((ref, query) {
  return ref.watch(appDatabaseProvider).watchGlossarySearch(query);
});

class SyncStatusNotifier extends StateNotifier<AsyncValue<String?>> {
  SyncStatusNotifier(this._ref) : super(const AsyncData<String?>(null));

  final Ref _ref;

  Future<void> syncLibrary() async {
    final sync = _ref.read(syncServiceProvider);
    if (!sync.isCloudEnabled) {
      state = const AsyncData<String?>('Offline mode');
      return;
    }
    state = const AsyncLoading<String?>();
    try {
      final result = await sync.syncAll();
      _ref.invalidate(glossaryCountProvider);
      state = AsyncData<String?>(
        'Synced ${result.booksSynced} books • ${result.glossarySynced} glossary updates',
      );
    } catch (e, st) {
      state = AsyncError<String?>(e, st);
    }
  }

  Future<void> syncBookOffline(BookModel book) async {
    final sync = _ref.read(syncServiceProvider);
    if (!sync.isCloudEnabled) return;
    state = const AsyncLoading<String?>();
    try {
      final pagesCount = await sync.syncBookPages(
        book.id,
        expectedRemoteTotalPages: book.totalPages,
      );
      final glossaryCount = await sync.syncGlossary();
      _ref.invalidate(glossaryCountProvider);
      state = AsyncData<String?>(
        'Downloaded $pagesCount page updates & $glossaryCount glossary entries for "${book.titleHindi}"',
      );
    } catch (e, st) {
      state = AsyncError<String?>(e, st);
    }
  }
}

final syncStatusProvider =
    StateNotifierProvider<SyncStatusNotifier, AsyncValue<String?>>((ref) {
  return SyncStatusNotifier(ref);
});
