import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/app.dart';
import 'package:msm_books/core/config/app_config.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/core/widgets/app_error_page.dart';
import 'package:msm_books/core/widgets/glass_card.dart';
import 'package:msm_books/data/local/app_database.dart';
import 'package:msm_books/data/local/database_connection.dart';
import 'package:msm_books/data/local/reader_preferences.dart';
import 'package:msm_books/features/auth/auth_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Theme(
      data: AppTheme.dark(),
      child: Material(
        color: const Color(0xFF070B0E),
        child: PremiumBackdrop(
          child: SingleChildScrollView(
            child: AppErrorView(error: details.exception),
          ),
        ),
      ),
    );
  };

  if (AppConfig.isSupabaseConfigured) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );
  }

  final db = AppDatabase(openAppDatabaseConnection());
  final prefs = await SharedPreferences.getInstance();
  final prefStore = ReaderPreferencesStore(prefs);

  runApp(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        readerPreferencesStoreProvider.overrideWithValue(prefStore),
      ],
      child: const MsmBooksApp(),
    ),
  );
}
