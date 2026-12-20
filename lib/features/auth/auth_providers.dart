import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/core/config/app_config.dart';
import 'package:msm_books/data/local/app_database.dart';
import 'package:msm_books/data/local/reader_preferences.dart';
import 'package:msm_books/data/remote/supabase_auth_service.dart';
import 'package:msm_books/data/remote/supabase_sync_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError('appDatabaseProvider must be overridden in main()');
});

final readerPreferencesStoreProvider = Provider<ReaderPreferencesStore>((ref) {
  throw UnimplementedError(
    'readerPreferencesStoreProvider must be overridden in main()',
  );
});

final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  if (!AppConfig.isSupabaseConfigured) return null;
  try {
    return Supabase.instance.client;
  } catch (_) {
    return null;
  }
});

final authServiceProvider = Provider<SupabaseAuthService>((ref) {
  return SupabaseAuthService(ref.watch(supabaseClientProvider));
});

final syncServiceProvider = Provider<SupabaseSyncService>((ref) {
  return SupabaseSyncService(
    ref.watch(appDatabaseProvider),
    ref.watch(supabaseClientProvider),
  );
});

final authUserProvider = StreamProvider<GoogleAuthUser?>((ref) {
  return ref.watch(authServiceProvider).watchAuthUser();
});

class AuthActionController extends StateNotifier<AsyncValue<void>> {
  AuthActionController(this._auth, this._sync)
      : super(const AsyncData<void>(null));

  final SupabaseAuthService _auth;
  final SupabaseSyncService _sync;

  Future<void> signInWithGoogle() =>
      _runAuthAction(_auth.signInWithGoogle);

  Future<void> signInWithGoogleBrowser() =>
      _runAuthAction(_auth.signInWithGoogleViaBrowser);

  Future<void> _runAuthAction(Future<void> Function() action) async {
    state = const AsyncLoading<void>();
    try {
      await action();
      try {
        await _sync.syncAll();
      } catch (_) {
        // Keep authenticated session active even if background sync hits offline network.
      }
      state = const AsyncData<void>(null);
    } catch (e, st) {
      state = AsyncError<void>(e, st);
    }
  }

  Future<void> signOut() async {
    state = const AsyncLoading<void>();
    try {
      await _auth.signOut();
      state = const AsyncData<void>(null);
    } catch (e, st) {
      state = AsyncError<void>(e, st);
    }
  }

  void clearError() {
    if (state.hasError) {
      state = const AsyncData<void>(null);
    }
  }
}

final authActionControllerProvider =
    StateNotifierProvider<AuthActionController, AsyncValue<void>>((ref) {
  return AuthActionController(
    ref.watch(authServiceProvider),
    ref.watch(syncServiceProvider),
  );
});
