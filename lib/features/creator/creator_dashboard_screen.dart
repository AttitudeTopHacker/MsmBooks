import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/core/widgets/glass_card.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/features/auth/auth_providers.dart';
import 'package:msm_books/features/auth/google_sign_in_sheet.dart';
import 'package:msm_books/features/creator/book_editor_screen.dart';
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

  Future<void> _showCreateOrEditBookDialog({BookModel? existing}) async {
    final hindiController =
        TextEditingController(text: existing?.titleHindi ?? '');
    final urduController =
        TextEditingController(text: existing?.titleUrdu ?? '');
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Create New Book' : 'Edit Book Title'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: hindiController,
                  autofocus: true,
                  style: const TextStyle(
                    fontFamily: AppConstants.hindiFontFamily,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Hindi / Display Title *',
                    hintText: 'उदा: दीवान-ए-ग़ालिब',
                  ),
                  validator: (val) => (val == null || val.trim().isEmpty)
                      ? 'Hindi title is required'
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: urduController,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontFamily: AppConstants.urduFontFamily,
                    height: 1.8,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Urdu Title (Optional)',
                    hintText: 'دیوانِ غالب',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(ctx).pop(true);
              }
            },
            child: Text(existing == null ? 'Create Draft' : 'Save'),
          ),
        ],
      ),
    );

    final titleHindi = hindiController.text.trim();
    final titleUrdu = urduController.text.trim();
    hindiController.dispose();
    urduController.dispose();

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final sync = ref.read(syncServiceProvider);
      if (existing == null) {
        final created = await sync.createBook(
          titleHindi: titleHindi,
          titleUrdu: titleUrdu,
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
          titleHindi: titleHindi,
          titleUrdu: titleUrdu,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Updated "$titleHindi".')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Action failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleBookStatus(BookModel book) async {
    final targetStatus =
        book.isPublished ? BookStatus.draft : BookStatus.published;
    setState(() => _busy = true);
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update status: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDeleteBook(BookModel book) async {
    final confirmed = await showDialog<bool>(
      context: context,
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

    setState(() => _busy = true);
    try {
      await ref.read(syncServiceProvider).deleteBook(book.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Deleted "${book.titleHindi}".')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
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
        appBar: AppBar(title: const Text('My Books / Drafts')),
        body: const PremiumBackdrop(child: GoogleSignInCard()),
      );
    }

    final myBooksAsync = ref.watch(myBooksProvider);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'My Books / Drafts',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            Text(
              user.displayName ?? user.email ?? 'Signed in with Google',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sync My Books',
            onPressed: _busy
                ? null
                : () => ref.read(syncStatusProvider.notifier).syncLibrary(),
            icon: const Icon(Icons.sync_rounded),
          ),
          TextButton.icon(
            onPressed: _busy
                ? null
                : () =>
                    ref.read(authActionControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Sign Out'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : () => _showCreateOrEditBookDialog(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Book'),
      ),
      body: PremiumBackdrop(
        child: Column(
          children: [
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: myBooksAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(child: Text('Error: $err')),
                data: (books) {
                  if (books.isEmpty) {
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: GlassCard(
                          margin: const EdgeInsets.all(24),
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.edit_note_rounded,
                                size: 56,
                                color: palette.goldAccent,
                              ),
                              const SizedBox(height: 14),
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
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 20),
                              FilledButton.icon(
                                onPressed: () => _showCreateOrEditBookDialog(),
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('Create First Book'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }

                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 960),
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
                        itemCount: books.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 14),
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
                                  builder: (_) => ReaderScreen(bookId: book.id),
                                ),
                              );
                            },
                            onTogglePublish: () => _toggleBookStatus(book),
                            onEditTitle: () =>
                                _showCreateOrEditBookDialog(existing: book),
                            onDelete: () => _confirmDeleteBook(book),
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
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
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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
                          isPub ? 'Published' : 'Draft (Private)',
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
                    onSelected: (value) {
                      if (value == 'edit') onEditTitle();
                      if (value == 'delete') onDelete();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'edit',
                        child: Text('Rename Book'),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete Book'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              book.titleHindi,
              style: theme.textTheme.titleMedium?.copyWith(
                fontFamily: AppConstants.hindiFontFamily,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (book.titleUrdu != null && book.titleUrdu!.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  book.titleUrdu!,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontFamily: AppConstants.urduFontFamily,
                    fontSize: 16,
                    height: 1.75,
                    color: const Color(0xFFF2D28B),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Divider(
              color: Colors.white.withValues(alpha: 0.10),
              height: 16,
            ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: onOpenEditor,
                  icon: const Icon(Icons.post_add_rounded, size: 18),
                  label: const Text('Add / Edit Pages'),
                ),
                OutlinedButton.icon(
                  onPressed: onPreviewReader,
                  icon: const Icon(
                    Icons.chrome_reader_mode_outlined,
                    size: 18,
                  ),
                  label: const Text('Read'),
                ),
                OutlinedButton.icon(
                  onPressed: onEditTitle,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Update Book'),
                ),
                OutlinedButton.icon(
                  onPressed: onDelete,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                    side: BorderSide(
                      color: theme.colorScheme.error.withValues(alpha: 0.45),
                    ),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Delete Book'),
                ),
                OutlinedButton.icon(
                  onPressed: onTogglePublish,
                  icon: Icon(
                    isPub
                        ? Icons.visibility_off_outlined
                        : Icons.publish_rounded,
                    size: 18,
                  ),
                  label: Text(isPub ? 'Move to Draft' : 'Publish Book'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
