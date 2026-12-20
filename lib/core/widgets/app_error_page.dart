import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/core/widgets/glass_card.dart';
import 'package:msm_books/data/remote/supabase_auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum AppErrorKind {
  serverError,
  authorizationDenied,
  signInFailed,
  signInCancelled,
  networkError,
  unexpected,
}

/// Sanitized classification of runtime, auth, network, and server errors into
/// user-facing diagnostics without exposing secrets or raw tokens.
class AppErrorInfo {
  const AppErrorInfo({
    required this.kind,
    required this.statusLabel,
    required this.title,
    required this.message,
    required this.icon,
    this.technicalDetails,
  });

  final AppErrorKind kind;
  final String statusLabel;
  final String title;
  final String message;
  final IconData icon;
  final String? technicalDetails;

  Color accentColor(AppPalette palette) {
    return switch (kind) {
      AppErrorKind.serverError => const Color(0xFFFF7A6B),
      AppErrorKind.authorizationDenied => const Color(0xFFFFB25B),
      AppErrorKind.signInFailed => const Color(0xFFFF8E72),
      AppErrorKind.signInCancelled => palette.goldAccent,
      AppErrorKind.networkError => const Color(0xFF69C6FF),
      AppErrorKind.unexpected => const Color(0xFFFF7A6B),
    };
  }

  static String? _sanitizeDetails(String? raw) {
    if (raw == null) return null;
    var cleaned = raw.trim();
    if (cleaned.isEmpty) return null;
    cleaned = cleaned.replaceAll(
      RegExp(r'eyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+'),
      '[redacted-token]',
    );
    cleaned = cleaned.replaceAll(
      RegExp(r'(sb_[a-zA-Z0-9_\-]+|sbp_[a-zA-Z0-9_\-]+)'),
      '[redacted-key]',
    );
    if (cleaned.length > 260) {
      cleaned = '${cleaned.substring(0, 260)}...';
    }
    return cleaned;
  }

  factory AppErrorInfo.from(Object error) {
    if (error is PostgrestException) {
      final code = error.code?.trim();
      final msgLower =
          '${error.message} ${error.details ?? ''} ${error.hint ?? ''}'
              .toLowerCase();
      if ((code != null && code.startsWith('5')) ||
          msgLower.contains('internal server error') ||
          msgLower.contains('500') ||
          msgLower.contains('502') ||
          msgLower.contains('503')) {
        return AppErrorInfo(
          kind: AppErrorKind.serverError,
          statusLabel: 'HTTP ${code ?? '500'} • SERVER ERROR',
          title: 'Internal Server Error',
          message:
              'Supabase returned an internal server error while processing your request. Please retry in a moment or continue reading offline.',
          icon: Icons.dns_rounded,
          technicalDetails: _sanitizeDetails(error.message),
        );
      }
      if (code == '42501' ||
          code == 'PGRST301' ||
          msgLower.contains('permission denied') ||
          msgLower.contains('row-level security') ||
          msgLower.contains('unauthorized') ||
          msgLower.contains('401') ||
          msgLower.contains('403') ||
          msgLower.contains('jwt')) {
        return AppErrorInfo(
          kind: AppErrorKind.authorizationDenied,
          statusLabel: '403 • AUTHORIZATION DENIED',
          title: 'Authorization Denied',
          message:
              'Your session is missing permission or expired for this action. Please sign in again with Google to verify access.',
          icon: Icons.gpp_bad_rounded,
          technicalDetails: _sanitizeDetails(error.message),
        );
      }
      return AppErrorInfo(
        kind: AppErrorKind.serverError,
        statusLabel: 'CLOUD • ${code ?? 'ERROR'}',
        title: 'Cloud Request Failed',
        message:
            'The cloud service could not complete this operation right now. Your offline library remains safe on this device.',
        icon: Icons.warning_amber_rounded,
        technicalDetails: _sanitizeDetails(error.message),
      );
    }

    if (error is AuthException) {
      final status = error.statusCode?.trim();
      final msgLower = error.message.toLowerCase();
      if (status == '500' ||
          msgLower.contains('internal server error') ||
          msgLower.contains('server_error') ||
          msgLower.contains('unexpected_failure')) {
        return AppErrorInfo(
          kind: AppErrorKind.serverError,
          statusLabel: 'HTTP ${status ?? '500'} • AUTH SERVER ERROR',
          title: 'Authentication Server Error',
          message:
              'The sign-in server encountered an internal error. Please try signing in again after a moment.',
          icon: Icons.dns_rounded,
          technicalDetails: _sanitizeDetails(error.message),
        );
      }
      if (status == '401' ||
          status == '403' ||
          msgLower.contains('access_denied') ||
          msgLower.contains('denied') ||
          msgLower.contains('unauthorized') ||
          msgLower.contains('forbidden')) {
        return AppErrorInfo(
          kind: AppErrorKind.authorizationDenied,
          statusLabel: 'AUTH • AUTHORIZATION DENIED',
          title: 'Authorization Denied',
          message:
              'Google or Supabase denied authorization for this sign-in request. Please verify your Google account consent and try again.',
          icon: Icons.gpp_bad_rounded,
          technicalDetails: _sanitizeDetails(error.message),
        );
      }
      if (msgLower.contains('cancel') &&
          !msgLower.contains('credential manager')) {
        return AppErrorInfo(
          kind: AppErrorKind.signInCancelled,
          statusLabel: 'AUTH • CANCELLED',
          title: 'Google Sign-In Cancelled',
          message: 'You cancelled Google Sign-In before completing it.',
          icon: Icons.person_off_rounded,
          technicalDetails: _sanitizeDetails(error.message),
        );
      }
      return AppErrorInfo(
        kind: AppErrorKind.signInFailed,
        statusLabel: 'AUTH • SIGN-IN FAILED',
        title: 'Google Sign-In Failed',
        message:
            'We could not complete Google Sign-In. Please retry or check your account and network connection.',
        icon: Icons.no_accounts_rounded,
        technicalDetails: _sanitizeDetails(error.message),
      );
    }

    if (error is GoogleSignInException) {
      if (error.code == GoogleSignInExceptionCode.canceled ||
          error.code == GoogleSignInExceptionCode.interrupted) {
        if (SupabaseAuthService.isUserCancelDescription(error.description)) {
          return const AppErrorInfo(
            kind: AppErrorKind.signInCancelled,
            statusLabel: 'AUTH • CANCELLED',
            title: 'Google Sign-In Cancelled',
            message: 'Google sign-in was cancelled before finishing.',
            icon: Icons.person_off_rounded,
          );
        }
        return AppErrorInfo(
          kind: AppErrorKind.signInFailed,
          statusLabel: 'GOOGLE AUTH • REJECTED',
          title: 'Native Google Sign-In Failed',
          message:
              'Android Credential Manager rejected Google Sign-In. Check app SHA-1/OAuth config or try Browser Sign-In.',
          icon: Icons.no_accounts_rounded,
          technicalDetails: _sanitizeDetails(error.description),
        );
      }
      if (error.code == GoogleSignInExceptionCode.clientConfigurationError ||
          error.code == GoogleSignInExceptionCode.providerConfigurationError) {
        return AppErrorInfo(
          kind: AppErrorKind.authorizationDenied,
          statusLabel: 'OAUTH • CONFIG DENIED',
          title: 'Sign-In Authorization Mismatch',
          message:
              'Google OAuth rejected this app client configuration. Check Android SHA-1 and Web Client ID settings.',
          icon: Icons.gpp_bad_rounded,
          technicalDetails: error.code.name,
        );
      }
      return AppErrorInfo(
        kind: AppErrorKind.signInFailed,
        statusLabel: 'GOOGLE AUTH • FAILED',
        title: 'Google Sign-In Failed',
        message:
            'Google Sign-In could not be completed right now. Please try again.',
        icon: Icons.no_accounts_rounded,
        technicalDetails: error.code.name,
      );
    }

    if (error is SocketException || error is TimeoutException) {
      return AppErrorInfo(
        kind: AppErrorKind.networkError,
        statusLabel: 'NETWORK • OFFLINE',
        title: 'Connection Unavailable',
        message:
            'Could not reach Supabase right now. Check your internet connection or continue reading cached offline books.',
        icon: Icons.wifi_off_rounded,
        technicalDetails: _sanitizeDetails(error.toString()),
      );
    }

    final raw = error.toString();
    final lower = raw.toLowerCase();
    if (lower.contains('internal server error') ||
        lower.contains('http 500') ||
        lower.contains('status 500') ||
        lower.contains('502 bad gateway') ||
        lower.contains('503 service unavailable')) {
      return AppErrorInfo(
        kind: AppErrorKind.serverError,
        statusLabel: 'HTTP 500 • SERVER ERROR',
        title: 'Internal Server Error',
        message:
            'The server returned an unexpected internal error. Please try again shortly or continue offline.',
        icon: Icons.dns_rounded,
        technicalDetails: _sanitizeDetails(raw),
      );
    }
    if (lower.contains('access_denied') ||
        lower.contains('authorization denied') ||
        lower.contains('permission denied') ||
        lower.contains('unauthorized') ||
        lower.contains('403 forbidden') ||
        lower.contains('401 unauthorized')) {
      return AppErrorInfo(
        kind: AppErrorKind.authorizationDenied,
        statusLabel: '403 • AUTHORIZATION DENIED',
        title: 'Authorization Denied',
        message:
            'Access was denied or your login session has expired. Please sign in with Google again.',
        icon: Icons.gpp_bad_rounded,
        technicalDetails: _sanitizeDetails(raw),
      );
    }
    if ((lower.contains('cancelled') || lower.contains('canceled')) &&
        !lower.contains('credential manager')) {
      return AppErrorInfo(
        kind: AppErrorKind.signInCancelled,
        statusLabel: 'AUTH • CANCELLED',
        title: 'Google Sign-In Cancelled',
        message: 'Google sign-in was cancelled before finishing.',
        icon: Icons.person_off_rounded,
        technicalDetails: _sanitizeDetails(raw),
      );
    }
    if (lower.contains('sign in') ||
        lower.contains('sign-in') ||
        lower.contains('timed out')) {
      return AppErrorInfo(
        kind: AppErrorKind.signInFailed,
        statusLabel: 'AUTH • SIGN-IN FAILED',
        title: 'Sign-In Failed',
        message:
            'Authentication could not be completed. Please try signing in with Google again.',
        icon: Icons.no_accounts_rounded,
        technicalDetails: _sanitizeDetails(raw),
      );
    }
    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('connection refused') ||
        lower.contains('network') ||
        lower.contains('offline')) {
      return AppErrorInfo(
        kind: AppErrorKind.networkError,
        statusLabel: 'NETWORK • OFFLINE',
        title: 'Connection Error',
        message:
            'Could not reach the server. Check your internet connection or continue reading offline books.',
        icon: Icons.wifi_off_rounded,
        technicalDetails: _sanitizeDetails(raw),
      );
    }

    return AppErrorInfo(
      kind: AppErrorKind.unexpected,
      statusLabel: 'APP • PROBLEM DETECTED',
      title: 'Something Went Wrong',
      message:
          'An unexpected error interrupted this action. You can retry or return safely to the Library.',
      icon: Icons.error_outline_rounded,
      technicalDetails: _sanitizeDetails(raw),
    );
  }
}

/// Reusable centered error status card matching MsmBooks' Royal Emerald & Gold
/// glass design for inline AsyncValue errors as well as full-page errors.
class AppErrorView extends StatelessWidget {
  const AppErrorView({
    super.key,
    required this.error,
    this.onRetry,
    this.onSignIn,
    this.onBrowserSignIn,
    this.onContinueOffline,
    this.retryLabel = 'Retry',
  });

  final Object error;
  final VoidCallback? onRetry;
  final VoidCallback? onSignIn;
  final VoidCallback? onBrowserSignIn;
  final VoidCallback? onContinueOffline;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final info = error is AppErrorInfo
        ? error as AppErrorInfo
        : AppErrorInfo.from(error);
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final accent = info.accentColor(palette);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: GlassCard(
          key: const Key('app_error_view'),
          margin: const EdgeInsets.all(20),
          padding: const EdgeInsets.all(26),
          highlighted: true,
          highlightColor: accent,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.14),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.55),
                    width: 1.4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.18),
                      blurRadius: 24,
                    ),
                  ],
                ),
                child: Icon(info.icon, size: 32, color: accent),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: accent.withValues(alpha: 0.35)),
                ),
                child: Text(
                  info.statusLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                info.title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                info.message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: palette.mutedInk,
                  height: 1.45,
                ),
              ),
              if (info.technicalDetails != null) ...[
                const SizedBox(height: 14),
                Theme(
                  data: theme.copyWith(dividerColor: Colors.transparent),
                  child: Material(
                    color: Colors.white.withValues(alpha: 0.04),
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.10),
                      ),
                    ),
                    child: ExpansionTile(
                      dense: true,
                      tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                      childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      title: Text(
                        'Technical Details',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: palette.mutedInk,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      children: [
                        SelectableText(
                          info.technicalDetails!,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.85),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (onRetry != null ||
                  onSignIn != null ||
                  onBrowserSignIn != null ||
                  onContinueOffline != null) ...[
                const SizedBox(height: 20),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    if (onRetry != null)
                      FilledButton.icon(
                        onPressed: onRetry,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: Text(retryLabel),
                      ),
                    if (onSignIn != null)
                      FilledButton.tonalIcon(
                        onPressed: onSignIn,
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: const Text('Sign In Again'),
                      ),
                    if (onBrowserSignIn != null)
                      OutlinedButton.icon(
                        onPressed: onBrowserSignIn,
                        icon: const Icon(Icons.open_in_browser_rounded, size: 18),
                        label: const Text('Use Browser Sign-In'),
                      ),
                    if (onContinueOffline != null)
                      OutlinedButton.icon(
                        onPressed: onContinueOffline,
                        icon: const Icon(
                          Icons.library_books_outlined,
                          size: 18,
                        ),
                        label: const Text('Back / Offline Library'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-page problem screen shown on critical server errors (500), sign-in
/// failures, or authorization/access-denied responses.
class AppErrorPage extends StatelessWidget {
  const AppErrorPage({
    super.key,
    required this.error,
    this.onRetry,
    this.onSignIn,
    this.onBrowserSignIn,
  });

  final Object error;
  final Future<void> Function()? onRetry;
  final Future<void> Function()? onSignIn;
  final Future<void> Function()? onBrowserSignIn;

  /// Returns `true` when [error] represents a server/auth/access failure that
  /// warrants presenting the dedicated full-page error screen.
  static bool shouldOpenFullPage(Object error) {
    final info = AppErrorInfo.from(error);
    return info.kind == AppErrorKind.serverError ||
        info.kind == AppErrorKind.authorizationDenied ||
        info.kind == AppErrorKind.signInFailed;
  }

  static Future<void> show(
    BuildContext context, {
    required Object error,
    Future<void> Function()? onRetry,
    Future<void> Function()? onSignIn,
    Future<void> Function()? onBrowserSignIn,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AppErrorPage(
          error: error,
          onRetry: onRetry,
          onSignIn: onSignIn,
          onBrowserSignIn: onBrowserSignIn,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      key: const Key('app_error_page'),
      body: PremiumBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 16, 4),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${AppConstants.appName} • Status',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const Spacer(),
                    Text(
                      AppConstants.organization,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: palette.mutedInk,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: AppErrorView(
                    error: error,
                    onRetry: onRetry == null
                        ? null
                        : () {
                            final callback = onRetry!;
                            Navigator.of(context).maybePop();
                            callback();
                          },
                    onSignIn: onSignIn == null
                        ? null
                        : () {
                            final callback = onSignIn!;
                            Navigator.of(context).maybePop();
                            callback();
                          },
                    onBrowserSignIn: onBrowserSignIn == null
                        ? null
                        : () {
                            final callback = onBrowserSignIn!;
                            Navigator.of(context).maybePop();
                            callback();
                          },
                    onContinueOffline: () => Navigator.of(context).maybePop(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows the full [AppErrorPage] on server (500), sign-in failure, or
/// authorization/access-denied errors, and a SnackBar with a `Details` action
/// for transient/offline failures.
Future<void> presentOperationError(
  BuildContext context,
  Object error, {
  Future<void> Function()? onRetry,
  Future<void> Function()? onSignIn,
}) async {
  if (!context.mounted) return;
  if (AppErrorPage.shouldOpenFullPage(error)) {
    await AppErrorPage.show(
      context,
      error: error,
      onRetry: onRetry,
      onSignIn: onSignIn,
    );
    return;
  }
  final info = AppErrorInfo.from(error);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('${info.title}: ${info.message}'),
      action: SnackBarAction(
        label: 'Details',
        onPressed: () {
          if (!context.mounted) return;
          AppErrorPage.show(
            context,
            error: error,
            onRetry: onRetry,
            onSignIn: onSignIn,
          );
        },
      ),
    ),
  );
}
