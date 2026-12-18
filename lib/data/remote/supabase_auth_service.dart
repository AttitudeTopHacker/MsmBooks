import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:msm_books/core/config/app_config.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class GoogleAuthUser {
  const GoogleAuthUser({
    required this.id,
    this.email,
    this.displayName,
    this.avatarUrl,
  });

  final String id;
  final String? email;
  final String? displayName;
  final String? avatarUrl;

  factory GoogleAuthUser.fromSupabaseUser(User user) {
    final meta = user.userMetadata ?? const <String, dynamic>{};
    return GoogleAuthUser(
      id: user.id,
      email: user.email,
      displayName:
          (meta['full_name'] as String?) ?? (meta['name'] as String?),
      avatarUrl: (meta['avatar_url'] as String?) ?? (meta['picture'] as String?),
    );
  }
}

/// Handles Google-only authentication directly against Supabase Auth (PKCE).
///
/// - Mobile (Android/iOS): uses `signInWithOAuth(OAuthProvider.google)` with
///   deep-link redirect `io.msm.msmbooks://login-callback`.
/// - Desktop (Linux/Windows/macOS): spins up an ephemeral local loopback HTTP
///   callback server so Google OAuth PKCE completes cleanly in the system
///   browser without hardcoding any Google OAuth client ID or secret.
class SupabaseAuthService {
  SupabaseAuthService(this._client);

  final SupabaseClient? _client;
  HttpServer? _activeLoopbackServer;

  bool get isConfigured => _client != null && AppConfig.isSupabaseConfigured;

  GoogleAuthUser? get currentUser {
    final user = _client?.auth.currentUser;
    if (user == null) return null;
    return GoogleAuthUser.fromSupabaseUser(user);
  }

  Stream<GoogleAuthUser?> watchAuthUser() {
    final client = _client;
    if (client == null) {
      return Stream.value(null);
    }
    return client.auth.onAuthStateChange.map((event) {
      final user = event.session?.user ?? client.auth.currentUser;
      if (user == null) return null;
      return GoogleAuthUser.fromSupabaseUser(user);
    });
  }

  Future<void> signInWithGoogle() async {
    final client = _client;
    if (client == null || !AppConfig.isSupabaseConfigured) {
      throw StateError(
        'Cloud configuration is missing in this build. Pass SUPABASE_URL and SUPABASE_ANON_KEY via --dart-define-from-file.',
      );
    }

    final isDesktop = !kIsWeb &&
        (Platform.isLinux || Platform.isWindows || Platform.isMacOS);
    if (isDesktop) {
      await _signInDesktopLoopback(client);
      return;
    }

    final launched = await client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: AppConstants.mobileOAuthRedirectUri,
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
    if (!launched) {
      throw StateError('Could not launch browser for Google Sign-In.');
    }
  }

  Future<void> _signInDesktopLoopback(SupabaseClient client) async {
    await cancelPendingDesktopSignIn();

    HttpServer server;
    try {
      server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        AppConfig.desktopOAuthPort,
      );
    } on SocketException {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    }
    _activeLoopbackServer = server;

    final redirectUri =
        'http://127.0.0.1:${server.port}${AppConstants.desktopOAuthCallbackPath}';

    final completer = Completer<Uri>();

    late final StreamSubscription<HttpRequest> sub;
    sub = server.listen(
      (request) async {
        final uri = request.uri;
        if (uri.path != AppConstants.desktopOAuthCallbackPath) {
          request.response.statusCode = HttpStatus.noContent;
          await request.response.close();
          return;
        }

        // If provider returned tokens in URL fragment (implicit fallback),
        // bridge fragment parameters to query parameters cleanly.
        final hasAuthParams = uri.queryParameters.containsKey('code') ||
            uri.queryParameters.containsKey('error') ||
            uri.queryParameters.containsKey('access_token');

        if (!hasAuthParams) {
          request.response.headers.contentType = ContentType.html;
          request.response.write(_fragmentRelayHtml);
          await request.response.close();
          return;
        }

        final hasError = uri.queryParameters.containsKey('error');
        request.response.headers.contentType = ContentType.html;
        request.response.write(
          hasError
              ? _resultHtml(
                  title: 'Sign-In Cancelled',
                  message:
                      'Google sign-in did not complete. You can close this tab and try again in MsmBooks.',
                )
              : _resultHtml(
                  title: 'Signed In to MsmBooks',
                  message:
                      'Google sign-in succeeded. You may close this browser tab and return to MsmBooks.',
                ),
        );
        await request.response.close();

        if (!completer.isCompleted) {
          completer.complete(
            Uri.parse('http://127.0.0.1:${server.port}$uri'),
          );
        }
      },
      onError: (Object error, StackTrace st) {
        if (!completer.isCompleted) {
          completer.completeError(error, st);
        }
      },
      onDone: () {
        if (!completer.isCompleted) {
          completer.completeError(
            StateError('Google sign-in was cancelled.'),
          );
        }
      },
    );

    try {
      final res = await client.auth.getOAuthSignInUrl(
        provider: OAuthProvider.google,
        redirectTo: redirectUri,
      );
      final launched = await launchUrl(
        Uri.parse(res.url),
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw StateError('Unable to open system browser for Google Sign-In.');
      }

      final callbackUri = await completer.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () {
          throw TimeoutException(
            'Google sign-in timed out. Please try again.',
          );
        },
      );

      if (callbackUri.queryParameters.containsKey('error')) {
        final description =
            callbackUri.queryParameters['error_description'] ??
                callbackUri.queryParameters['error'] ??
                'Authentication cancelled';
        throw AuthException(description);
      }

      await client.auth.getSessionFromUrl(callbackUri);
    } finally {
      await sub.cancel();
      if (_activeLoopbackServer == server) {
        _activeLoopbackServer = null;
      }
      await server.close(force: true);
    }
  }

  Future<void> cancelPendingDesktopSignIn() async {
    final existing = _activeLoopbackServer;
    _activeLoopbackServer = null;
    if (existing != null) {
      await existing.close(force: true);
    }
  }

  Future<void> signOut() async {
    await cancelPendingDesktopSignIn();
    await _client?.auth.signOut();
  }

  static const String _fragmentRelayHtml = '''
<!DOCTYPE html>
<html>
<head><meta charset="utf-8"><title>Completing MsmBooks Sign-In...</title></head>
<body>
<p>Completing sign-in...</p>
<script>
  if (window.location.hash && window.location.hash.length > 1) {
    window.location.replace(window.location.pathname + '?' + window.location.hash.substring(1));
  } else {
    document.body.innerHTML = '<p>No authentication response received. You can close this window.</p>';
  }
</script>
</body>
</html>
''';

  static String _resultHtml({required String title, required String message}) {
    return '''
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <title>$title</title>
  <style>
    body { font-family: system-ui, sans-serif; background: #f7f4ec; color: #23190f; display: flex; align-items: center; justify-content: center; height: 100vh; margin: 0; }
    .card { background: #fff; border: 1px solid #e4d8be; border-radius: 16px; padding: 32px; max-width: 420px; text-align: center; box-shadow: 0 8px 24px rgba(0,0,0,0.06); }
    h1 { font-size: 20px; margin-top: 0; color: #1f5b4c; }
    p { font-size: 15px; line-height: 1.5; }
  </style>
</head>
<body>
  <div class="card">
    <h1>$title</h1>
    <p>$message</p>
  </div>
</body>
</html>
''';
  }
}
