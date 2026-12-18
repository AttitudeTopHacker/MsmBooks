import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/core/config/app_config.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/features/auth/auth_providers.dart';
import 'package:msm_books/features/library/library_providers.dart';
import 'package:msm_books/features/reader/reader_screen.dart';

class PublicLibraryScreen extends ConsumerWidget {
  const PublicLibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final booksAsync = ref.watch(publishedBooksProvider);
    final query = ref.watch(librarySearchQueryProvider);
    final syncState = ref.watch(syncStatusProvider);
    final glossaryCount = ref.watch(glossaryCountProvider).valueOrNull ?? 0;
    final theme = Theme.of(context);

    ref.listen<AsyncValue<String?>>(syncStatusProvider, (prev, next) {
      if (next.hasError) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sync failed: ${next.error}')),
        );
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              AppConstants.appName,
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            Text(
              'Published Library • $glossaryCount offline glossary words',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Offline Glossary',
            onPressed: () => _showOfflineGlossaryDialog(context),
            icon: const Icon(Icons.menu_book_outlined),
          ),
          if (AppConfig.isSupabaseConfigured)
            IconButton(
              tooltip: 'Sync Published Books & Glossary',
              onPressed: syncState.isLoading
                  ? null
                  : () => ref.read(syncStatusProvider.notifier).syncLibrary(),
              icon: syncState.isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync_rounded),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          if (syncState.valueOrNull != null && !syncState.isLoading)
            MaterialBanner(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              content: Text(syncState.valueOrNull!),
              leading: const Icon(Icons.cloud_done_rounded, size: 18),
              actions: [
                TextButton(
                  onPressed: () => ref.invalidate(syncStatusProvider),
                  child: const Text('Dismiss'),
                ),
              ],
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: TextField(
                  onChanged: (val) =>
                      ref.read(librarySearchQueryProvider.notifier).state = val,
                  decoration: const InputDecoration(
                    hintText: 'Search published Urdu / Hindi books...',
                    prefixIcon: Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: booksAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Database error: $err')),
              data: (books) {
                final filtered = query.trim().isEmpty
                    ? books
                    : books.where((b) {
                        final q = query.trim().toLowerCase();
                        return b.titleHindi.toLowerCase().contains(q) ||
                            (b.titleUrdu?.toLowerCase().contains(q) ?? false);
                      }).toList();

                if (filtered.isEmpty) {
                  return _EmptyLibraryView(
                    hasAnyBooks: books.isNotEmpty,
                    onLoadSample: () async {
                      await ref
                          .read(syncServiceProvider)
                          .loadOfflineSampleBook();
                      ref.invalidate(glossaryCountProvider);
                    },
                    onSync: AppConfig.isSupabaseConfigured
                        ? () =>
                            ref.read(syncStatusProvider.notifier).syncLibrary()
                        : null,
                  );
                }

                return LayoutBuilder(
                  builder: (ctx, constraints) {
                    final width = constraints.maxWidth;
                    final crossAxisCount = width >= 980
                        ? 3
                        : width >= 640
                            ? 2
                            : 1;

                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1080),
                        child: RefreshIndicator(
                          onRefresh: () => ref
                              .read(syncStatusProvider.notifier)
                              .syncLibrary(),
                          child: GridView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: crossAxisCount,
                              crossAxisSpacing: 14,
                              mainAxisSpacing: 14,
                              mainAxisExtent: 210,
                            ),
                            itemCount: filtered.length,
                            itemBuilder: (ctx, index) {
                              final book = filtered[index];
                              return _PublishedBookCard(
                                book: book,
                                onOpen: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          ReaderScreen(bookId: book.id),
                                    ),
                                  );
                                },
                                onDownloadOffline:
                                    AppConfig.isSupabaseConfigured &&
                                            !book.pendingSync
                                        ? () => ref
                                            .read(syncStatusProvider.notifier)
                                            .syncBookOffline(book)
                                        : null,
                              );
                            },
                          ),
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
    );
  }

  void _showOfflineGlossaryDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => const _OfflineGlossaryBrowserDialog(),
    );
  }
}

class _PublishedBookCard extends StatelessWidget {
  const _PublishedBookCard({
    required this.book,
    required this.onOpen,
    this.onDownloadOffline,
  });

  final BookModel book;
  final VoidCallback onOpen;
  final VoidCallback? onDownloadOffline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = book.totalPages;
    final hasProgress = book.lastReadPage > 0 && total > 0;
    final progressRatio =
        hasProgress ? (book.lastReadPage / total).clamp(0.0, 1.0) : 0.0;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (book.titleUrdu != null &&
                            book.titleUrdu!.trim().isNotEmpty)
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              book.titleUrdu!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.rtl,
                              style: TextStyle(
                                fontFamily: AppConstants.urduFontFamily,
                                fontSize: 16,
                                height: 1.6,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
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
                      ],
                    ),
                  ),
                ],
              ),
              const Spacer(),
              if (hasProgress) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Page ${book.lastReadPage} / $total',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '${(progressRatio * 100).round()}%',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progressRatio,
                    minHeight: 5,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _CardBadge(
                          icon: Icons.auto_stories_outlined,
                          label: '$total ${total == 1 ? 'Page' : 'Pages'}',
                          color: theme.colorScheme.primaryContainer,
                          textColor: theme.colorScheme.onPrimaryContainer,
                        ),
                        _CardBadge(
                          icon: book.isOfflineSynced
                              ? Icons.offline_pin_rounded
                              : Icons.cloud_download_outlined,
                          label: book.isOfflineSynced
                              ? 'Offline Ready'
                              : '${book.cachedPagesCount}/$total Cached',
                          color: book.isOfflineSynced
                              ? const Color(0xFFE3F2EA)
                              : theme.colorScheme.surfaceContainerHighest,
                          textColor: book.isOfflineSynced
                              ? const Color(0xFF1A5D3B)
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                  if (onDownloadOffline != null && !book.isOfflineSynced)
                    IconButton(
                      tooltip: 'Sync book offline',
                      onPressed: onDownloadOffline,
                      icon: const Icon(Icons.download_for_offline_outlined),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardBadge extends StatelessWidget {
  const _CardBadge({
    required this.icon,
    required this.label,
    required this.color,
    required this.textColor,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: textColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyLibraryView extends StatelessWidget {
  const _EmptyLibraryView({
    required this.hasAnyBooks,
    required this.onLoadSample,
    this.onSync,
  });

  final bool hasAnyBooks;
  final VoidCallback onLoadSample;
  final VoidCallback? onSync;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.library_books_outlined,
                size: 58,
                color: theme.colorScheme.primary.withValues(alpha: 0.7),
              ),
              const SizedBox(height: 16),
              Text(
                hasAnyBooks
                    ? 'No books match your search'
                    : 'No published books cached yet',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                hasAnyBooks
                    ? 'Try a different Hindi or Urdu book title.'
                    : 'Sync with Supabase to fetch published Urdu-to-Hindi books, or load the offline sample book to test the reader.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              if (!hasAnyBooks) ...[
                const SizedBox(height: 20),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    if (onSync != null)
                      FilledButton.icon(
                        onPressed: onSync,
                        icon: const Icon(Icons.sync_rounded),
                        label: const Text('Sync Published Books'),
                      ),
                    OutlinedButton.icon(
                      onPressed: onLoadSample,
                      icon: const Icon(Icons.auto_stories_rounded),
                      label: const Text('Load Offline Sample Book'),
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

class _OfflineGlossaryBrowserDialog extends ConsumerStatefulWidget {
  const _OfflineGlossaryBrowserDialog();

  @override
  ConsumerState<_OfflineGlossaryBrowserDialog> createState() =>
      _OfflineGlossaryBrowserDialogState();
}

class _OfflineGlossaryBrowserDialogState
    extends ConsumerState<_OfflineGlossaryBrowserDialog> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final resultsAsync = ref.watch(glossarySearchProvider(_query));
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Offline Hindi Glossary',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'Search word (nukta optional, e.g. खामोश)...',
                  prefixIcon: Icon(Icons.search_rounded),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: resultsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('Error: $e')),
                  data: (items) {
                    if (items.isEmpty) {
                      return const Center(
                        child: Text('No glossary words found yet.'),
                      );
                    }
                    return ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (ctx, i) {
                        final item = items[i];
                        return ListTile(
                          title: Text(
                            item.word,
                            style: const TextStyle(
                              fontFamily: AppConstants.hindiFontFamily,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            item.relatedWords.join(' • '),
                            style: const TextStyle(
                              fontFamily: AppConstants.hindiFontFamily,
                            ),
                          ),
                          trailing: item.isPhrase
                              ? const Chip(label: Text('Phrase'))
                              : null,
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
