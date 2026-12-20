import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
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

/// Handles Google-only authentication directly against Supabase Auth:
///
/// - Android: 100% Native Google Sign-In (`google_sign_in` + `signInWithIdToken`)
///   with zero browser redirects, configured via compile-time `GOOGLE_WEB_CLIENT_ID`.
/// - Desktop (Linux/Windows/macOS): local loopback HTTP PKCE callback server.
/// - iOS: deep-link OAuth (`io.msm.msmbooks://login-callback`).
class SupabaseAuthService {
  SupabaseAuthService(this._client);

  final SupabaseClient? _client;
  HttpServer? _activeLoopbackServer;
  static bool _googleInitialized = false;

  bool get isConfigured => _client != null && AppConfig.isSupabaseConfigured;

  GoogleAuthUser? get currentUser {
    final user = _client?.auth.currentUser;
    if (user == null) return null;
    return GoogleAuthUser.fromSupabaseUser(user);
  }

  Stream<GoogleAuthUser?> watchAuthUser() async* {
    final client = _client;
    if (client == null) {
      yield null;
      return;
    }
    yield currentUser;
    yield* client.auth.onAuthStateChange.map((event) {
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

    if (!kIsWeb && Platform.isAndroid) {
      await _signInAndroidNative(client);
      return;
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

  Future<void> _signInAndroidNative(SupabaseClient client) async {
    final webClientId = AppConfig.googleWebClientId.trim();
    if (webClientId.isEmpty) {
      throw StateError(
        'Native Android Google Sign-In requires GOOGLE_WEB_CLIENT_ID in build config.',
      );
    }

    if (!_googleInitialized) {
      await GoogleSignIn.instance.initialize(serverClientId: webClientId);
      _googleInitialized = true;
    }

    try {
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthException(
          'Google Sign-In did not return an ID token.',
        );
      }

      String? accessToken;
      try {
        final authz =
            await account.authorizationClient.authorizationForScopes(
          const ['email', 'profile'],
        );
        accessToken = authz?.accessToken;
      } catch (_) {
        // Optional when Credential Manager ID token already verifies user claims.
      }

      await client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      );
    } on GoogleSignInException catch (e) {
      throw mapNativeGoogleSignInException(e);
    }
  }

  /// Browser OAuth fallback for Android devices whose Google Credential
  /// Manager rejects or cancels native sign-in, or iOS OAuth.
  Future<void> signInWithGoogleViaBrowser() async {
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

  static bool isUserCancelDescription(String? raw) {
    final desc = raw?.trim() ?? '';
    if (desc.isEmpty) return true;
    final lower = desc.toLowerCase();
    return lower.contains('activity is cancelled by the user') ||
        lower.contains('activity is canceled by the user') ||
        lower.contains('canceled by the user') ||
        lower.contains('cancelled by the user') ||
        lower.contains('canceled by user') ||
        lower.contains('cancelled by user');
  }

  static Object mapNativeGoogleSignInException(GoogleSignInException e) {
    final desc = e.description?.trim() ?? '';
    if (e.code == GoogleSignInExceptionCode.canceled ||
        e.code == GoogleSignInExceptionCode.interrupted) {
      if (isUserCancelDescription(desc)) {
        return StateError('Google sign-in was cancelled.');
      }
      return AuthException('Google Credential Manager failed: $desc');
    }
    final detail = desc.isNotEmpty
        ? desc
        : (e.details?.toString().trim().isNotEmpty == true
            ? e.details.toString().trim()
            : 'Native Google sign-in failed (${e.code.name}).');
    return AuthException(detail);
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
            Uri.parse('http://127.0.0.1:${server.port}').resolveUri(uri),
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
        final code = callbackUri.queryParameters['error'] ?? '';
        final description =
            callbackUri.queryParameters['error_description'] ??
                (code.isNotEmpty ? code : 'Authentication cancelled');
        final combined = code.isNotEmpty &&
                !description.toLowerCase().contains(code.toLowerCase())
            ? '$code: $description'
            : description;
        throw AuthException(combined);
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
    if (!kIsWeb && Platform.isAndroid && _googleInitialized) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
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
    body { font-family: system-ui, sans-serif; background: #060A0E; color: #F5F1E8; display: flex; align-items: center; justify-content: center; height: 100vh; margin: 0; }
    .card { background: rgba(24, 35, 44, 0.85); border: 1px solid rgba(231, 194, 120, 0.35); border-radius: 20px; padding: 32px; max-width: 420px; text-align: center; box-shadow: 0 20px 44px rgba(0,0,0,0.45); }
    h1 { font-size: 20px; margin-top: 0; color: #E7C278; }
    p { font-size: 15px; line-height: 1.5; color: #9BA8B7; }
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
