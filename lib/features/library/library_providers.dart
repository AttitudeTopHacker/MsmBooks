import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/data/models/word_meaning_model.dart';
import 'package:msm_books/features/auth/auth_providers.dart';

final publishedBooksProvider = StreamProvider<List<BookModel>>((ref) {
  return ref.watch(appDatabaseProvider).watchPublishedBooks();
});

final librarySearchQueryProvider = StateProvider<String>((ref) => '');

final glossaryCountProvider = StreamProvider<int>((ref) {
  return ref.watch(appDatabaseProvider).watchGlossaryCount();
});

final glossarySearchProvider =
    StreamProvider.family<List<WordMeaningModel>, String>((ref, query) {
  return ref.watch(appDatabaseProvider).watchGlossarySearch(query);
});

class SyncStatusNotifier extends StateNotifier<AsyncValue<String?>> {
  SyncStatusNotifier(this._ref) : super(const AsyncData<String?>(null));

  final Ref _ref;

  Future<void> syncLibrary({bool silent = false}) async {
    final sync = _ref.read(syncServiceProvider);
    if (!sync.isCloudEnabled) {
      state = const AsyncData<String?>('Offline mode');
      return;
    }
    state = const AsyncLoading<String?>();
    try {
      final result = await sync.syncAll();
      state = AsyncData<String?>(
        'Synced ${result.booksSynced} books • ${result.glossarySynced} glossary updates',
      );
    } catch (e, st) {
      if (silent) {
        // Offline-first startup continues cleanly from cached SQLite data.
        state = const AsyncData<String?>('Offline mode — showing cached library');
        return;
      }
      state = AsyncError<String?>(
        StateError('Could not reach Supabase right now. Showing offline data.'),
        st,
      );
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
      state = AsyncData<String?>(
        'Downloaded $pagesCount page updates & $glossaryCount glossary entries for "${book.titleHindi}"',
      );
    } catch (e, st) {
      state = AsyncError<String?>(
        StateError('Offline download failed. Please check your internet connection.'),
        st,
      );
    }
  }
}

final syncStatusProvider =
    StateNotifierProvider<SyncStatusNotifier, AsyncValue<String?>>((ref) {
  return SyncStatusNotifier(ref);
});
