/// Compile-time configuration loaded exclusively via `--dart-define` or
/// `--dart-define-from-file=config/env.json`.
///
/// Secrets, OAuth client IDs, and keys are never hardcoded in source code
/// and never displayed in the UI.
class AppConfig {
  const AppConfig._();

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String _supabasePublishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static const String googleWebClientId =
      String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const int desktopOAuthPort =
      int.fromEnvironment('OAUTH_REDIRECT_PORT', defaultValue: 54321);

  static String get supabasePublishableKey =>
      _supabasePublishableKey.trim().isNotEmpty
          ? _supabasePublishableKey.trim()
          : _supabaseAnonKey.trim();

  static bool get isSupabaseConfigured =>
      supabaseUrl.trim().isNotEmpty && supabasePublishableKey.isNotEmpty;
}
