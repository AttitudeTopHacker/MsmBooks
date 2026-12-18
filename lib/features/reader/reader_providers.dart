import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/data/local/reader_preferences.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/data/models/page_model.dart';
import 'package:msm_books/features/auth/auth_providers.dart';

class ReaderSettingsNotifier extends StateNotifier<ReaderSettingsState> {
  ReaderSettingsNotifier(this._store) : super(_store.load());

  final ReaderPreferencesStore _store;

  Future<void> setThemeMode(ReaderThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _store.save(state);
  }

  Future<void> setViewMode(ReaderViewMode mode) async {
    state = state.copyWith(viewMode: mode);
    await _store.save(state);
  }

  Future<void> toggleViewMode() async {
    final next = state.viewMode == ReaderViewMode.bilingual
        ? ReaderViewMode.hindiOnly
        : ReaderViewMode.bilingual;
    await setViewMode(next);
  }

  Future<void> increaseFontScale() async {
    final next = (state.fontScale + 0.1).clamp(0.75, 1.8);
    state = state.copyWith(fontScale: double.parse(next.toStringAsFixed(2)));
    await _store.save(state);
  }

  Future<void> decreaseFontScale() async {
    final next = (state.fontScale - 0.1).clamp(0.75, 1.8);
    state = state.copyWith(fontScale: double.parse(next.toStringAsFixed(2)));
    await _store.save(state);
  }

  Future<void> toggleGlossaryHints() async {
    state = state.copyWith(showGlossaryHints: !state.showGlossaryHints);
    await _store.save(state);
  }
}

final readerSettingsProvider =
    StateNotifierProvider<ReaderSettingsNotifier, ReaderSettingsState>((ref) {
  return ReaderSettingsNotifier(ref.watch(readerPreferencesStoreProvider));
});

final bookDetailProvider =
    StreamProvider.family<BookModel?, String>((ref, bookId) {
  return ref.watch(appDatabaseProvider).watchBookById(bookId);
});

final orderedPageNumbersProvider =
    FutureProvider.family<List<int>, String>((ref, bookId) {
  return ref.watch(appDatabaseProvider).getOrderedPageNumbers(bookId);
});

class RenderedPageData {
  const RenderedPageData({
    required this.page,
    required this.glossaryHintKeys,
  });

  final BookPageModel page;
  final Set<String> glossaryHintKeys;
}

final pageContentProvider = FutureProvider.family<RenderedPageData?,
    ({String bookId, int pageNumber})>((ref, args) async {
  final db = ref.watch(appDatabaseProvider);
  final page = await db.getPageByNumber(args.bookId, args.pageNumber);
  if (page == null) return null;
  final hintKeys = await db.findExistingSearchKeysForLines(page.lines);
  return RenderedPageData(page: page, glossaryHintKeys: hintKeys);
});
