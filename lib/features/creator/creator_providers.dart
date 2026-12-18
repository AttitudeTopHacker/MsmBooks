import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/data/local/app_database.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/features/auth/auth_providers.dart';

final myBooksProvider = StreamProvider<List<BookModel>>((ref) {
  final user = ref.watch(authUserProvider).valueOrNull;
  if (user == null) {
    return Stream.value(const <BookModel>[]);
  }
  return ref.watch(appDatabaseProvider).watchBooksByOwner(user.id);
});

final bookPageSummariesProvider =
    StreamProvider.family<List<PageSummary>, String>((ref, bookId) {
  return ref.watch(appDatabaseProvider).watchPageSummaries(bookId);
});

final maxPageNumberProvider =
    FutureProvider.family<int, String>((ref, bookId) {
  return ref.watch(appDatabaseProvider).getMaxPageNumberForBook(bookId);
});
