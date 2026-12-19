import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/core/widgets/app_error_page.dart';
import 'package:msm_books/core/widgets/glass_card.dart';
import 'package:msm_books/core/widgets/shimmer.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/features/auth/auth_providers.dart';
import 'package:msm_books/features/auth/google_sign_in_sheet.dart';
import 'package:msm_books/features/creator/book_editor_screen.dart';
import 'package:msm_books/features/creator/book_title_dialog.dart';
import 'package:msm_books/features/creator/creator_providers.dart';
import 'package:msm_books/features/library/library_providers.dart';
import 'package:msm_books/features/reader/reader_screen.dart';

class CreatorDashboardScreen extends ConsumerStatefulWidget {
  const CreatorDashboardScreen({super.key});

  @override
  ConsumerState<CreatorDashboardScreen> createState() =>
      _CreatorDashboardScreenState();
}

class _CreatorDashboardScreenState
    extends ConsumerState<CreatorDashboardScreen> {
  bool _busy = false;
  String? _busyStage;
  String? _busyDetail;
  double? _busyProgress;

  void _setBusy(String? stage, {String? detail, double? progress}) {
    setState(() {
      _busy = stage != null;
      _busyStage = stage;
      _busyDetail = detail;
      _busyProgress = progress;
    });
  }

  Future<void> _showCreateOrEditBookDialog({BookModel? existing}) async {
    final result = await showBookTitleDialog(context, existing: existing);
    if (result == null || !mounted) return;

    _setBusy(
      existing == null ? 'Creating Book Draft...' : 'Updating Book Title...',
      detail: 'Saving metadata to Supabase & local storage',
      progress: 0.45,
    );
    try {
      final sync = ref.read(syncServiceProvider);
      if (existing == null) {
        final created = await sync.createBook(
          titleHindi: result.titleHindi,
          titleUrdu: result.titleUrdu,
        );
        if (!mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => BookEditorScreen(bookId: created.id),
          ),
        );
      } else {
        await sync.updateBookMetadata(
          bookId: existing.id,
          titleHindi: result.titleHindi,
          titleUrdu: result.titleUrdu,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Updated "${result.titleHindi}".')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      await presentOperationError(context, e);
    } finally {
      if (mounted) _setBusy(null);
    }
  }

  Future<void> _toggleBookStatus(BookModel book) async {
    final targetStatus =
        book.isPublished ? BookStatus.draft : BookStatus.published;
    _setBusy(
      targetStatus == BookStatus.published
          ? 'Publishing "${book.titleHindi}"...'
          : 'Moving "${book.titleHindi}" to Drafts...',
      detail: 'Syncing visibility status with Supabase',
      progress: 0.55,
    );
    try {
      await ref.read(syncServiceProvider).updateBookStatus(
            bookId: book.id,
            status: targetStatus,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            targetStatus == BookStatus.published
                ? '"${book.titleHindi}" is now Published on the Public Home!'
                : '"${book.titleHindi}" moved back to Drafts.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      await presentOperationError(
        context,
        e,
        onRetry: () => _toggleBookStatus(book),
      );
    } finally {
      if (mounted) _setBusy(null);
    }
  }

  Future<void> _confirmDeleteBook(BookModel book) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Book?'),
        content: Text(
          'Delete "${book.titleHindi}" and all ${book.totalPages} pages permanently from Supabase and local storage?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    _setBusy(
      'Deleting "${book.titleHindi}"...',
      detail: 'Removing book & pages from Supabase and SQLite',
      progress: 0.6,
    );
    try {
      await ref.read(syncServiceProvider).deleteBook(book.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Deleted "${book.titleHindi}".')),
      );
    } catch (e) {
      if (!mounted) return;
      await presentOperationError(context, e);
    } finally {
      if (mounted) _setBusy(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authAsync = ref.watch(authUserProvider);
    final user = authAsync.valueOrNull;
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    if (user == null) {
      return Scaffold(
        body: PremiumBackdrop(
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _CreatorFloatingHeader(
                  subtitle: 'Sign in with Google to create & publish books',
                  busy: _busy,
                ),
                const Expanded(child: GoogleSignInCard()),
              ],
            ),
          ),
        ),
      );
    }

    final myBooksAsync = ref.watch(myBooksProvider);
    final syncState = ref.watch(syncStatusProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : () => _showCreateOrEditBookDialog(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Book'),
      ),
      body: PremiumBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _CreatorFloatingHeader(
                subtitle:
                    user.displayName ?? user.email ?? 'Signed in with Google',
                busy: _busy,
                onSync: () =>
                    ref.read(syncStatusProvider.notifier).syncLibrary(),
                onSignOut: () =>
                    ref.read(authActionControllerProvider.notifier).signOut(),
              ),
              if (_busyStage != null)
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: UploadProgressCard(
                      stage: _busyStage!,
                      detail: _busyDetail,
                      fraction: _busyProgress,
                      margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                    ),
                  ),
                )
              else if (syncState.isLoading)
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: const UploadProgressCard(
                      stage: 'Syncing My Books & Drafts...',
                      detail: 'Refreshing book status and pages from Supabase',
                      margin: EdgeInsets.fromLTRB(16, 4, 16, 10),
                    ),
                  ),
                ),
              Expanded(
                child: myBooksAsync.when(
                  loading: () => const BookCardShimmerGrid(
                    cardHeight: 232,
                    bottomPadding: 92,
                  ),
                  error: (err, _) => AppErrorView(
                    error: err,
                    onRetry: () => ref.invalidate(myBooksProvider),
                  ),
                  data: (books) {
                    if (books.isEmpty && syncState.isLoading) {
                      return const BookCardShimmerGrid(
                        cardHeight: 232,
                        bottomPadding: 92,
                      );
                    }
                    if (books.isEmpty) {
                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: GlassCard(
                            margin: const EdgeInsets.all(24),
                            padding: const EdgeInsets.all(30),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 58,
                                  height: 58,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        palette.spineStart,
                                        palette.spineEnd,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: palette.goldAccent
                                          .withValues(alpha: 0.45),
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.edit_note_rounded,
                                    size: 30,
                                    color: palette.goldAccent,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'No books created yet',
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Create a draft book, copy the auto-numbered Gemini prompt, and import verified Urdu-to-Hindi pages.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: palette.mutedInk,
                                    height: 1.45,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 22),
                                FilledButton.icon(
                                  onPressed: () =>
                                      _showCreateOrEditBookDialog(),
                                  icon: const Icon(Icons.add_rounded),
                                  label: const Text('Create First Book'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }

                    return LayoutBuilder(
                      builder: (ctx, constraints) {
                        final width = constraints.maxWidth;
                        final crossAxisCount = width >= 1020
                            ? 3
                            : width >= 660
                                ? 2
                                : 1;

                        return Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1120),
                            child: GridView.builder(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 12, 16, 92),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                crossAxisSpacing: 16,
                                mainAxisSpacing: 16,
                                mainAxisExtent: 232,
                              ),
                              itemCount: books.length,
                              itemBuilder: (ctx, idx) {
                                final book = books[idx];
                                return _CreatorBookCard(
                                  book: book,
                                  onOpenEditor: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            BookEditorScreen(bookId: book.id),
                                      ),
                                    );
                                  },
                                  onPreviewReader: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            ReaderScreen(bookId: book.id),
                                      ),
                                    );
                                  },
                                  onTogglePublish: () =>
                                      _toggleBookStatus(book),
                                  onEditTitle: () =>
                                      _showCreateOrEditBookDialog(
                                    existing: book,
                                  ),
                                  onDelete: () => _confirmDeleteBook(book),
                                );
                              },
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreatorFloatingHeader extends StatelessWidget {
  const _CreatorFloatingHeader({
    required this.subtitle,
    required this.busy,
    this.onSync,
    this.onSignOut,
  });

  final String subtitle;
  final bool busy;
  final VoidCallback? onSync;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: GlassCard(
            borderRadius: 18,
            blurSigma: 20,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [palette.spineStart, palette.spineEnd],
                    ),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: palette.goldAccent.withValues(alpha: 0.50),
                    ),
                  ),
                  child: Icon(
                    Icons.edit_note_rounded,
                    size: 20,
                    color: palette.goldAccent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'My Books / Drafts',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: palette.mutedInk,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onSync != null)
                  IconButton(
                    tooltip: 'Sync My Books',
                    onPressed: busy ? null : onSync,
                    icon: Icon(Icons.sync_rounded, color: palette.emeraldAccent),
                  ),
                if (onSignOut != null) ...[
                  const SizedBox(width: 4),
                  OutlinedButton.icon(
                    onPressed: busy ? null : onSignOut,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 17),
                    label: const Text('Sign Out'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CreatorBookCard extends StatelessWidget {
  const _CreatorBookCard({
    required this.book,
    required this.onOpenEditor,
    required this.onPreviewReader,
    required this.onTogglePublish,
    required this.onEditTitle,
    required this.onDelete,
  });

  final BookModel book;
  final VoidCallback onOpenEditor;
  final VoidCallback onPreviewReader;
  final VoidCallback onTogglePublish;
  final VoidCallback onEditTitle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final isPub = book.isPublished;

    return GlassCard(
      borderRadius: 24,
      blurSigma: 22,
      highlighted: isPub,
      highlightColor: isPub ? palette.emeraldAccent : palette.goldAccent,
      onTap: onOpenEditor,
      padding: const EdgeInsets.all(10),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.06),
              Colors.white.withValues(alpha: 0.015),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.085),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4.5,
                    ),
                    decoration: BoxDecoration(
                      color: isPub ? palette.successBg : palette.draftBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6.5,
                          height: 6.5,
                          decoration: BoxDecoration(
                            color: isPub
                                ? palette.emeraldAccent
                                : palette.goldAccent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isPub ? 'Published' : 'Draft',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isPub ? palette.successFg : palette.draftFg,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(10),
                    ),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFFE7C278),
                        Color(0xFFC49540),
                      ],
                    ),
                  ),
                  child: Text(
                    '${book.totalPages} ${book.totalPages == 1 ? 'Page' : 'Pages'}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF1B1304),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: PopupMenuButton<String>(
                    tooltip: 'Book actions',
                    offset: const Offset(0, 6),
                    padding: const EdgeInsets.all(6),
                    icon: Icon(
                      Icons.more_vert_rounded,
                      size: 20,
                      color: palette.mutedInk,
                    ),
                    onSelected: (value) {
                      if (value == 'read') onPreviewReader();
                      if (value == 'edit') onEditTitle();
                      if (value == 'delete') onDelete();
                    },
                    itemBuilder: (_) => [
                      buildStyledPopupItem(
                        value: 'read',
                        icon: Icons.chrome_reader_mode_outlined,
                        label: 'Read Book',
                        accentColor: palette.emeraldAccent,
                      ),
                      buildStyledPopupItem(
                        value: 'edit',
                        icon: Icons.edit_outlined,
                        label: 'Update Book',
                        accentColor: palette.goldAccent,
                      ),
                      const PopupMenuDivider(height: 8),
                      buildStyledPopupItem(
                        value: 'delete',
                        icon: Icons.delete_outline_rounded,
                        label: 'Delete Book',
                        accentColor: theme.colorScheme.error,
                        isDestructive: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (book.titleUrdu != null && book.titleUrdu!.trim().isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    book.titleUrdu!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: AppConstants.urduFontFamily,
                      fontSize: 16,
                      height: 1.75,
                      color: const Color(0xFFF2D28B),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
            ],
            Text(
              book.titleHindi,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontFamily: AppConstants.hindiFontFamily,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
            const Spacer(),
            Divider(
              color: Colors.white.withValues(alpha: 0.10),
              height: 14,
            ),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onOpenEditor,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.post_add_rounded, size: 16),
                    label: const Text(
                      'Add / Edit Pages',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onTogglePublish,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: Icon(
                      isPub
                          ? Icons.visibility_off_outlined
                          : Icons.publish_rounded,
                      size: 16,
                    ),
                    label: Text(
                      isPub ? 'Move to Draft' : 'Publish Book',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
