import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:msm_books/core/config/app_config.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/core/widgets/app_error_page.dart';
import 'package:msm_books/core/widgets/glass_card.dart';
import 'package:msm_books/data/remote/supabase_auth_service.dart';
import 'package:msm_books/features/auth/auth_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class GoogleSignInCard extends ConsumerWidget {
  const GoogleSignInCard({
    super.key,
    this.title = 'Creator Sign-In',
    this.subtitle =
        'Sign in with your Google account to create books, manage drafts, and publish updates.',
    this.isDialog = false,
    this.onClose,
  });

  final String title;
  final String subtitle;
  final bool isDialog;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actionState = ref.watch(authActionControllerProvider);
    final isConfigured = AppConfig.isSupabaseConfigured;
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

    Future<void> retryNativeSignIn() {
      ref.read(authActionControllerProvider.notifier).clearError();
      return ref.read(authActionControllerProvider.notifier).signInWithGoogle();
    }

    Future<void> tryBrowserSignIn() {
      ref.read(authActionControllerProvider.notifier).clearError();
      return ref
          .read(authActionControllerProvider.notifier)
          .signInWithGoogleBrowser();
    }

    if (isDialog && onClose != null) {
      ref.listen(authUserProvider, (prev, next) {
        if (prev?.valueOrNull == null && next.valueOrNull != null) {
          onClose!();
        }
      });
    }

    ref.listen<AsyncValue<void>>(authActionControllerProvider, (prev, next) {
      if (!(prev?.hasError ?? false) && next.hasError && next.error != null) {
        final err = next.error!;
        if (AppErrorPage.shouldOpenFullPage(err)) {
          final navigator = Navigator.of(context);
          if (isDialog && onClose != null) {
            onClose!();
          }
          navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => AppErrorPage(
                error: err,
                onSignIn: retryNativeSignIn,
                onBrowserSignIn: isAndroid ? tryBrowserSignIn : null,
              ),
            ),
          );
        }
      }
    });

    final cardContent = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: GlassCard(
        margin: isDialog ? EdgeInsets.zero : const EdgeInsets.all(24),
        padding: EdgeInsets.fromLTRB(28, isDialog ? 16 : 28, 28, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isDialog && onClose != null)
              Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  tooltip: 'Close',
                  onPressed: onClose,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: palette.mutedInk,
                  ),
                ),
              ),
            Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [palette.spineStart, palette.spineEnd],
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: palette.goldAccent.withValues(alpha: 0.55),
                  ),
                ),
                child: Icon(
                  Icons.auto_stories_rounded,
                  size: 32,
                  color: palette.goldAccent,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                title,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                subtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: palette.mutedInk,
                  height: 1.45,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              if (!isConfigured)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.cloud_off_rounded,
                        color: palette.mutedInk,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Cloud sign-in is disabled in this offline build. Offline reading remains fully available.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                if (actionState.hasError) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _sanitizeAuthError(actionState.error),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                        if (actionState.error != null) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            alignment: WrapAlignment.end,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              if (isAndroid)
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    foregroundColor:
                                        theme.colorScheme.onErrorContainer,
                                  ),
                                  onPressed: actionState.isLoading
                                      ? null
                                      : tryBrowserSignIn,
                                  icon: const Icon(
                                    Icons.open_in_browser_rounded,
                                    size: 15,
                                  ),
                                  label: const Text(
                                    'Try Browser Sign-In Instead',
                                  ),
                                ),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  foregroundColor:
                                      theme.colorScheme.onErrorContainer,
                                ),
                                onPressed: () {
                                  AppErrorPage.show(
                                    context,
                                    error: actionState.error!,
                                    onSignIn: retryNativeSignIn,
                                    onBrowserSignIn:
                                        isAndroid ? tryBrowserSignIn : null,
                                  );
                                },
                                icon: const Icon(
                                  Icons.open_in_new_rounded,
                                  size: 15,
                                ),
                                label: const Text('View Error Page'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: actionState.isLoading
                        ? null
                        : () => ref
                            .read(authActionControllerProvider.notifier)
                            .signInWithGoogle(),
                    icon: actionState.isLoading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const _GoogleMarkIcon(),
                    label: Text(
                      actionState.isLoading
                          ? 'Waiting for Google Sign-In...'
                          : 'Continue with Google',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );

    return isDialog ? cardContent : Center(child: cardContent);
  }

  String _sanitizeAuthError(Object? error) {
    final normalized = error is GoogleSignInException
        ? SupabaseAuthService.mapNativeGoogleSignInException(error)
        : error;
    if (normalized is AuthException) {
      final cleanMsg = normalized.message.trim();
      if (cleanMsg.isNotEmpty && cleanMsg.length <= 220) {
        return cleanMsg;
      }
    }
    final msg = normalized?.toString() ?? 'Sign-in failed.';
    if (msg.contains('GOOGLE_WEB_CLIENT_ID')) {
      return 'Native Google Sign-In build configuration is missing.';
    }
    if (msg.contains('timed out')) {
      return 'Sign-in timed out. Please complete Google sign-in in the browser.';
    }
    if (msg.contains('cancelled')) {
      return 'Google sign-in was cancelled.';
    }
    return 'Google sign-in could not be completed. Please check your connection and try again.';
  }
}

class _GoogleMarkIcon extends StatelessWidget {
  const _GoogleMarkIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
      child: const Text(
        'G',
        style: TextStyle(
          color: Color(0xFF143C31),
          fontWeight: FontWeight.w800,
          fontSize: 14,
        ),
      ),
    );
  }
}
