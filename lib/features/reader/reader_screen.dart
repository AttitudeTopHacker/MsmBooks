import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/core/utils/hindi_word_normalizer.dart';
import 'package:msm_books/core/widgets/app_error_page.dart';
import 'package:msm_books/data/local/reader_preferences.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/data/models/page_model.dart';
import 'package:msm_books/features/auth/auth_providers.dart';
import 'package:msm_books/features/reader/reader_providers.dart';
import 'package:msm_books/features/reader/word_lookup_popup.dart';

class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({
    super.key,
    required this.bookId,
    this.initialPageNumber,
  });

  final String bookId;
  final int? initialPageNumber;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  PageController? _pageController;
  int _currentIndex = 0;
  bool _initializedIndex = false;
  bool _syncingBook = false;
  final FocusNode _keyboardFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    Future.microtask(_syncBookIncremental);
  }

  @override
  void dispose() {
    _pageController?.dispose();
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  Future<void> _syncBookIncremental() async {
    final sync = ref.read(syncServiceProvider);
    if (!sync.isCloudEnabled) return;
    if (mounted) {
      setState(() => _syncingBook = true);
    }
    try {
      final pagesChanged = await sync.syncBookPages(widget.bookId);
      final glossaryChanged = await sync.syncGlossary();
      if (!mounted) return;
      if (pagesChanged > 0) {
        ref.invalidate(orderedPageNumbersProvider(widget.bookId));
      }
      if (pagesChanged > 0 || glossaryChanged > 0) {
        ref.invalidate(pageContentProvider);
      }
    } catch (_) {
      // Offline reading continues uninterrupted using locally cached pages.
    } finally {
      if (mounted) {
        setState(() => _syncingBook = false);
      }
    }
  }

  Future<void> _initControllerIfNeeded(List<int> pageNumbers) async {
    if (_initializedIndex) return;
    _initializedIndex = true;

    int targetPageNo = widget.initialPageNumber ??
        await ref.read(appDatabaseProvider).getReadingProgress(widget.bookId);

    var initialIdx = pageNumbers.indexOf(targetPageNo);
    if (initialIdx < 0) {
      initialIdx = 0;
    }

    if (!mounted) return;
    setState(() {
      _currentIndex = initialIdx;
      _pageController = PageController(initialPage: initialIdx);
    });
  }

  void _onPageChanged(int index, List<int> pageNumbers) {
    setState(() => _currentIndex = index);
    if (index >= 0 && index < pageNumbers.length) {
      ref
          .read(appDatabaseProvider)
          .saveReadingProgress(widget.bookId, pageNumbers[index]);
    }
  }

  void _goToIndex(int targetIndex, int totalCount) {
    final controller = _pageController;
    if (controller == null || targetIndex < 0 || targetIndex >= totalCount) {
      return;
    }
    controller.animateToPage(
      targetIndex,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _openJumpToPageDialog(
    List<int> pageNumbers,
    ReaderColorPalette palette,
  ) async {
    if (pageNumbers.isEmpty) return;
    final currentPageNo = pageNumbers[_currentIndex];
    final controller = TextEditingController(text: '$currentPageNo');

    final selectedPage = await showDialog<int>(
      context: context,
      builder: (ctx) => Theme(
        data: AppTheme.forReader(palette),
        child: AlertDialog(
          backgroundColor: palette.surface,
          title: Text(
            'Jump to Page',
            style: TextStyle(color: palette.urduInk),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Available pages: ${pageNumbers.first} – ${pageNumbers.last} (${pageNumbers.length} total)',
                style: TextStyle(color: palette.mutedInk, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                autofocus: true,
                style: TextStyle(color: palette.urduInk),
                decoration: const InputDecoration(
                  labelText: 'Page number',
                ),
                onSubmitted: (val) {
                  Navigator.of(ctx).pop(int.tryParse(val.trim()));
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(ctx).pop(int.tryParse(controller.text.trim())),
              child: const Text('Go'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();

    if (selectedPage == null) return;
    var targetIndex = pageNumbers.indexOf(selectedPage);
    if (targetIndex < 0) {
      // Find closest page number
      targetIndex = pageNumbers.indexWhere((p) => p >= selectedPage);
      if (targetIndex < 0) targetIndex = pageNumbers.length - 1;
    }
    _goToIndex(targetIndex, pageNumbers.length);
  }

  void _openComfortControls(ReaderColorPalette palette) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Consumer(
        builder: (ctx, modalRef, _) {
          final settings = modalRef.watch(readerSettingsProvider);
          final notifier = modalRef.read(readerSettingsProvider.notifier);
          final currentPalette = ReaderColorPalette.forMode(settings.themeMode);

          return Theme(
            data: AppTheme.forReader(currentPalette),
            child: Material(
              color: currentPalette.surface,
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(22),
                ),
                side: BorderSide(color: currentPalette.cardBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Reading Comfort',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: currentPalette.urduInk,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Theme',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: currentPalette.mutedInk,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<ReaderThemeMode>(
                        segments: ReaderThemeMode.values
                            .map(
                              (m) => ButtonSegment<ReaderThemeMode>(
                                value: m,
                                label: Text(m.label),
                              ),
                            )
                            .toList(),
                        selected: {settings.themeMode},
                        onSelectionChanged: (set) {
                          notifier.setThemeMode(set.first);
                        },
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Script Layout',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: currentPalette.mutedInk,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<ReaderViewMode>(
                        segments: ReaderViewMode.values
                            .map(
                              (m) => ButtonSegment<ReaderViewMode>(
                                value: m,
                                label: Text(m.label),
                              ),
                            )
                            .toList(),
                        selected: {settings.viewMode},
                        onSelectionChanged: (set) {
                          final nextMode = set.first;
                          notifier.setViewMode(nextMode);
                          _showModeToast(nextMode, currentPalette);
                        },
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Urdu Font (${(settings.urduFontScale * 100).round()}%)',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: currentPalette.urduInk,
                              ),
                            ),
                          ),
                          OutlinedButton(
                            key: const Key('urdu_font_dec'),
                            onPressed: notifier.decreaseUrduFontScale,
                            child: const Text('A-'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            key: const Key('urdu_font_inc'),
                            onPressed: notifier.increaseUrduFontScale,
                            child: const Text('A+'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Hindi Font (${(settings.hindiFontScale * 100).round()}%)',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: currentPalette.urduInk,
                                  ),
                                ),
                                Text(
                                  settings.viewMode.showsHindi
                                      ? '${(18 * settings.hindiFontScale).round()}px Devanagari'
                                      : 'Hindi hidden (Only Urdu active)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: currentPalette.mutedInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton(
                            key: const Key('hindi_font_dec'),
                            onPressed: settings.viewMode.showsHindi
                                ? notifier.decreaseHindiFontScale
                                : null,
                            child: const Text('A-'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            key: const Key('hindi_font_inc'),
                            onPressed: settings.viewMode.showsHindi
                                ? notifier.increaseHindiFontScale
                                : null,
                            child: const Text('A+'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        key: const Key('hide_hindi_switch'),
                        contentPadding: EdgeInsets.zero,
                        value: !settings.viewMode.showsHindi,
                        onChanged: (hideHindi) {
                          notifier.setShowHindi(!hideHindi);
                          _showModeToast(
                            hideHindi
                                ? ReaderViewMode.urduOnly
                                : ReaderViewMode.bilingual,
                            currentPalette,
                          );
                        },
                        title: Text(
                          'Hide Hindi Transliteration',
                          style: TextStyle(
                            color: currentPalette.urduInk,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Read Urdu only without Hindi lines underneath',
                          style: TextStyle(
                            color: currentPalette.mutedInk,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: settings.showGlossaryHints,
                        onChanged: (_) => notifier.toggleGlossaryHints(),
                        title: Text(
                          'Glossary Hints (Dotted Underline)',
                          style: TextStyle(
                            color: currentPalette.urduInk,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          isDesktopPlatform
                              ? 'Click or right-click any Hindi word for offline meanings'
                              : 'Long-press any Hindi word for offline meanings',
                          style: TextStyle(
                            color: currentPalette.mutedInk,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  IconData _iconForViewMode(ReaderViewMode mode) => switch (mode) {
        ReaderViewMode.bilingual => Icons.translate_rounded,
        ReaderViewMode.hindiOnly => Icons.notes_rounded,
        ReaderViewMode.urduOnly => Icons.format_align_right_rounded,
      };

  Future<void> _cycleViewModeWithToast(ReaderColorPalette palette) async {
    await ref.read(readerSettingsProvider.notifier).cycleViewMode();
    if (!mounted) return;
    _showModeToast(ref.read(readerSettingsProvider).viewMode, palette);
  }

  void _showModeToast(ReaderViewMode mode, ReaderColorPalette palette) {
    final msg = switch (mode) {
      ReaderViewMode.bilingual => 'Urdu + Hindi (Cards) active',
      ReaderViewMode.hindiOnly => 'Only Hindi (Paragraph) active',
      ReaderViewMode.urduOnly => 'Only Urdu (Paragraph) active',
    };
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(milliseconds: 1400),
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 76),
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: palette.accent.withValues(alpha: 0.45)),
        ),
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_iconForViewMode(mode), size: 18, color: palette.accent),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                msg,
                style: TextStyle(
                  color: palette.urduInk,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(readerSettingsProvider);
    final palette = ReaderColorPalette.forMode(settings.themeMode);
    final bookAsync = ref.watch(bookDetailProvider(widget.bookId));
    final pageNumbersAsync = ref.watch(orderedPageNumbersProvider(widget.bookId));

    ref.listen<AsyncValue<List<int>>>(
      orderedPageNumbersProvider(widget.bookId),
      (prev, next) {
        final nums = next.valueOrNull;
        if (nums != null && nums.isNotEmpty) {
          _initControllerIfNeeded(nums);
        }
      },
    );

    final existingNums = pageNumbersAsync.valueOrNull;
    if (existingNums != null &&
        existingNums.isNotEmpty &&
        !_initializedIndex) {
      Future.microtask(() => _initControllerIfNeeded(existingNums));
    }

    final book = bookAsync.valueOrNull;

    return Theme(
      data: AppTheme.forReader(palette),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
            final nums = pageNumbersAsync.valueOrNull;
            if (nums != null) _goToIndex(_currentIndex - 1, nums.length);
          },
          const SingleActivator(LogicalKeyboardKey.arrowRight): () {
            final nums = pageNumbersAsync.valueOrNull;
            if (nums != null) _goToIndex(_currentIndex + 1, nums.length);
          },
        },
        child: Focus(
          focusNode: _keyboardFocusNode,
          autofocus: true,
          child: Scaffold(
            backgroundColor: palette.background,
            appBar: AppBar(
              backgroundColor: palette.surface,
              foregroundColor: palette.urduInk,
              elevation: 0,
              title: _ReaderTitle(book: book, palette: palette),
              actions: [
                if (_syncingBook)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else if (ref.read(syncServiceProvider).isCloudEnabled)
                  IconButton(
                    tooltip: 'Sync latest pages',
                    onPressed: _syncBookIncremental,
                    icon: const Icon(Icons.sync_rounded),
                  ),
                IconButton(
                  key: const Key('reader_view_mode_btn'),
                  tooltip: 'Switch Script View (${settings.viewMode.label})',
                  onPressed: () => _cycleViewModeWithToast(palette),
                  icon: Icon(
                    _iconForViewMode(settings.viewMode),
                    color: palette.accent,
                  ),
                ),
                IconButton(
                  tooltip: 'Reading Comfort & Themes',
                  onPressed: () => _openComfortControls(palette),
                  icon: const Icon(Icons.tune_rounded),
                ),
              ],
            ),
            body: pageNumbersAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => AppErrorView(
                error: err,
                onRetry: () =>
                    ref.invalidate(orderedPageNumbersProvider(widget.bookId)),
              ),
              data: (pageNumbers) {
                if (pageNumbers.isEmpty) {
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.menu_book_rounded,
                              size: 52,
                              color: palette.mutedInk,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'No pages cached for this book yet.',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: palette.urduInk,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              ref.read(syncServiceProvider).isCloudEnabled
                                  ? 'Tap Sync to fetch pages from Supabase, or add pages in Creator Workspace.'
                                  : 'Add pages in Creator Workspace or load the offline sample.',
                              style: TextStyle(color: palette.mutedInk),
                              textAlign: TextAlign.center,
                            ),
                            if (ref.read(syncServiceProvider).isCloudEnabled) ...[
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: _syncBookIncremental,
                                icon: const Icon(Icons.download_rounded),
                                label: const Text('Download Pages'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                }

                final controller = _pageController;
                if (controller == null) {
                  return const Center(child: CircularProgressIndicator());
                }

                final safeIndex = _currentIndex.clamp(0, pageNumbers.length - 1);
                final currentPageNo = pageNumbers[safeIndex];
                final progress = (safeIndex + 1) / pageNumbers.length;

                return Column(
                  children: [
                    LinearProgressIndicator(
                      value: progress,
                      minHeight: 2.5,
                      backgroundColor: palette.cardBorder,
                      valueColor: AlwaysStoppedAnimation<Color>(palette.accent),
                    ),
                    Expanded(
                      child: PageView.builder(
                        controller: controller,
                        itemCount: pageNumbers.length,
                        onPageChanged: (idx) => _onPageChanged(idx, pageNumbers),
                        itemBuilder: (ctx, index) {
                          final pageNo = pageNumbers[index];
                          return _ReaderPageView(
                            bookId: widget.bookId,
                            pageNumber: pageNo,
                            settings: settings,
                            palette: palette,
                          );
                        },
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: palette.surface,
                        border: Border(
                          top: BorderSide(color: palette.cardBorder),
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: SafeArea(
                        top: false,
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Previous Page',
                              onPressed: safeIndex > 0
                                  ? () => _goToIndex(
                                        safeIndex - 1,
                                        pageNumbers.length,
                                      )
                                  : null,
                              icon: const Icon(Icons.chevron_left_rounded),
                            ),
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => _openJumpToPageDialog(
                                  pageNumbers,
                                  palette,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                    horizontal: 12,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Page $currentPageNo  •  ${safeIndex + 1} / ${pageNumbers.length}',
                                        style: TextStyle(
                                          color: palette.urduInk,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      Text(
                                        switch (settings.viewMode) {
                                          ReaderViewMode.urduOnly =>
                                            'Swipe or use arrows to turn page • Tap here to jump page',
                                          ReaderViewMode.hindiOnly =>
                                            'Tap any Hindi word for meaning • Tap here to jump page',
                                          ReaderViewMode.bilingual =>
                                            isDesktopPlatform
                                                ? 'Click any Hindi word for meaning • Tap here to jump page'
                                                : 'Hold or tap any Hindi word for meaning • Tap here to jump page',
                                        },
                                        style: TextStyle(
                                          color: palette.mutedInk,
                                          fontSize: 11,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Next Page',
                              onPressed: safeIndex < pageNumbers.length - 1
                                  ? () => _goToIndex(
                                        safeIndex + 1,
                                        pageNumbers.length,
                                      )
                                  : null,
                              icon: const Icon(Icons.chevron_right_rounded),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ReaderTitle extends StatelessWidget {
  const _ReaderTitle({
    required this.book,
    required this.palette,
  });

  final BookModel? book;
  final ReaderColorPalette palette;

  @override
  Widget build(BuildContext context) {
    if (book == null) {
      return const Text('Reader');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          book!.titleHindi,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppConstants.hindiFontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: palette.urduInk,
          ),
        ),
        if (book!.titleUrdu != null && book!.titleUrdu!.trim().isNotEmpty)
          Text(
            book!.titleUrdu!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: AppConstants.urduFontFamily,
              fontSize: 13,
              color: palette.mutedInk,
              height: 1.55,
            ),
          ),
      ],
    );
  }
}

class _ReaderPageView extends ConsumerWidget {
  const _ReaderPageView({
    required this.bookId,
    required this.pageNumber,
    required this.settings,
    required this.palette,
  });

  final String bookId;
  final int pageNumber;
  final ReaderSettingsState settings;
  final ReaderColorPalette palette;

  Future<void> _handleWordLookup({
    required BuildContext context,
    required WidgetRef ref,
    required List<String> tokens,
    required int index,
  }) async {
    final current = tokens[index];
    final prev = index > 0 ? tokens[index - 1] : null;
    final next = index + 1 < tokens.length ? tokens[index + 1] : null;

    final result = await ref.read(appDatabaseProvider).lookupWord3Level(
          currentToken: current,
          prevToken: prev,
          nextToken: next,
        );

    final cleanCurrent = HindiWordNormalizer.cleanDisplayToken(current);
    final cleanNext =
        next == null ? '' : HindiWordNormalizer.cleanDisplayToken(next);
    final suggestedPhrase =
        cleanNext.isNotEmpty ? '$cleanCurrent $cleanNext' : null;

    if (!context.mounted) return;
    final changed = await showWordLookupPopup(
      context: context,
      initialResult: result,
      palette: palette,
      suggestedPhrase: suggestedPhrase,
    );

    if (changed) {
      ref.invalidate(
        pageContentProvider((bookId: bookId, pageNumber: pageNumber)),
      );
    }
  }

  bool _tokenHasGlossaryHint(
    List<String> tokens,
    int index,
    Set<String> hintKeys,
  ) {
    if (!settings.showGlossaryHints || hintKeys.isEmpty) return false;
    final current = HindiWordNormalizer.cleanDisplayToken(tokens[index]);
    if (current.isEmpty) return false;

    final singleKey = HindiWordNormalizer.normalizeToSearchKey(current);
    if (hintKeys.contains(singleKey)) return true;

    if (index + 1 < tokens.length) {
      final next = HindiWordNormalizer.cleanDisplayToken(tokens[index + 1]);
      if (next.isNotEmpty) {
        final forwardKey =
            HindiWordNormalizer.normalizeToSearchKey('$current $next');
        if (hintKeys.contains(forwardKey)) return true;
      }
    }

    if (index > 0) {
      final prev = HindiWordNormalizer.cleanDisplayToken(tokens[index - 1]);
      if (prev.isNotEmpty) {
        final backwardKey =
            HindiWordNormalizer.normalizeToSearchKey('$prev $current');
        if (hintKeys.contains(backwardKey)) return true;
      }
    }

    return false;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pageAsync = ref.watch(
      pageContentProvider((bookId: bookId, pageNumber: pageNumber)),
    );

    return pageAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => AppErrorView(
        error: err,
        onRetry: () => ref.invalidate(
          pageContentProvider((bookId: bookId, pageNumber: pageNumber)),
        ),
      ),
      data: (data) {
        if (data == null) {
          return const Center(child: Text('Page unavailable offline.'));
        }
        final page = data.page;
        final hintKeys = data.glossaryHintKeys;
        final urduFontSize = 21 * settings.urduFontScale;
        final hindiFontSize = 18 * settings.hindiFontScale;

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: palette.cardBorder),
                          ),
                          child: Text(
                            'Page ${page.pageNumber}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: palette.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (currentChild, previousChildren) => Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        ...previousChildren,
                        ?currentChild,
                      ],
                    ),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.016),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: _buildModeContent(
                      context: context,
                      ref: ref,
                      page: page,
                      hintKeys: hintKeys,
                      urduFontSize: urduFontSize,
                      hindiFontSize: hindiFontSize,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildModeContent({
    required BuildContext context,
    required WidgetRef ref,
    required BookPageModel page,
    required Set<String> hintKeys,
    required double urduFontSize,
    required double hindiFontSize,
  }) {
    switch (settings.viewMode) {
      case ReaderViewMode.hindiOnly:
        return _HindiParagraphView(
          key: const ValueKey<ReaderViewMode>(ReaderViewMode.hindiOnly),
          lines: page.lines,
          hindiFontSize: hindiFontSize,
          palette: palette,
          hasHint: (tokens, tokenIndex) =>
              _tokenHasGlossaryHint(tokens, tokenIndex, hintKeys),
          onWordTriggered: (tokens, tokenIndex) => _handleWordLookup(
            context: context,
            ref: ref,
            tokens: tokens,
            index: tokenIndex,
          ),
        );
      case ReaderViewMode.urduOnly:
        final urduParagraph = page.lines
            .map((l) => l.urdu.trim())
            .where((s) => s.isNotEmpty)
            .join(' ');
        return Padding(
          key: const ValueKey<ReaderViewMode>(ReaderViewMode.urduOnly),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              style: TextStyle(
                fontFamily: AppConstants.urduFontFamily,
                fontSize: urduFontSize,
                height: 2.25,
                color: palette.urduInk,
              ),
              child: Text(
                urduParagraph,
                textAlign: TextAlign.right,
              ),
            ),
          ),
        );
      case ReaderViewMode.bilingual:
        return RepaintBoundary(
          key: const ValueKey<ReaderViewMode>(ReaderViewMode.bilingual),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final line in page.lines)
                _BilingualLineBlock(
                  line: line,
                  urduFontSize: urduFontSize,
                  hindiFontSize: hindiFontSize,
                  palette: palette,
                  hasHint: (tokens, tokenIndex) =>
                      _tokenHasGlossaryHint(tokens, tokenIndex, hintKeys),
                  onWordTriggered: (tokens, tokenIndex) => _handleWordLookup(
                    context: context,
                    ref: ref,
                    tokens: tokens,
                    index: tokenIndex,
                  ),
                ),
            ],
          ),
        );
    }
  }
}

class _HindiParagraphView extends StatefulWidget {
  const _HindiParagraphView({
    super.key,
    required this.lines,
    required this.hindiFontSize,
    required this.palette,
    required this.hasHint,
    required this.onWordTriggered,
  });

  final List<BookLine> lines;
  final double hindiFontSize;
  final ReaderColorPalette palette;
  final bool Function(List<String> tokens, int index) hasHint;
  final void Function(List<String> tokens, int index) onWordTriggered;

  @override
  State<_HindiParagraphView> createState() => _HindiParagraphViewState();
}

class _HindiParagraphViewState extends State<_HindiParagraphView> {
  late List<String> _tokens;
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void initState() {
    super.initState();
    _rebuildTokensAndRecognizers();
  }

  @override
  void didUpdateWidget(covariant _HindiParagraphView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lines != widget.lines) {
      _rebuildTokensAndRecognizers();
    }
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  void _rebuildTokensAndRecognizers() {
    _disposeRecognizers();
    _tokens = [
      for (final line in widget.lines)
        if (line.hindi.trim().isNotEmpty)
          ...HindiWordNormalizer.tokenizeLine(line.hindi),
    ];
    for (var i = 0; i < _tokens.length; i++) {
      final index = i;
      _recognizers.add(
        TapGestureRecognizer()
          ..onTap = () => widget.onWordTriggered(_tokens, index),
      );
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_tokens.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          style: TextStyle(
            fontFamily: AppConstants.hindiFontFamily,
            fontSize: widget.hindiFontSize,
            height: 1.85,
            color: widget.palette.hindiInk,
          ),
          child: Text.rich(
            TextSpan(
              children: [
                for (var i = 0; i < _tokens.length; i++) ...[
                  TextSpan(
                    text: _tokens[i],
                    recognizer: _recognizers[i],
                    style: widget.hasHint(_tokens, i)
                        ? TextStyle(
                            decoration: TextDecoration.underline,
                            decorationStyle: TextDecorationStyle.dotted,
                            decorationColor: widget.palette.hintUnderline,
                            decorationThickness: 1.6,
                          )
                        : null,
                  ),
                  if (i + 1 < _tokens.length) const TextSpan(text: ' '),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BilingualLineBlock extends StatelessWidget {
  const _BilingualLineBlock({
    required this.line,
    required this.urduFontSize,
    required this.hindiFontSize,
    required this.palette,
    required this.hasHint,
    required this.onWordTriggered,
  });

  final BookLine line;
  final double urduFontSize;
  final double hindiFontSize;
  final ReaderColorPalette palette;
  final bool Function(List<String> tokens, int index) hasHint;
  final void Function(List<String> tokens, int index) onWordTriggered;

  @override
  Widget build(BuildContext context) {
    final tokens = HindiWordNormalizer.tokenizeLine(line.hindi);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (line.urdu.trim().isNotEmpty) ...[
            Directionality(
              textDirection: TextDirection.rtl,
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                style: TextStyle(
                  fontFamily: AppConstants.urduFontFamily,
                  fontSize: urduFontSize,
                  height: 2.05,
                  color: palette.urduInk,
                ),
                child: Text(
                  line.urdu,
                  textAlign: TextAlign.right,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Divider(
              color: palette.cardBorder.withValues(alpha: 0.7),
              height: 1,
            ),
            const SizedBox(height: 10),
          ],
          Directionality(
            textDirection: TextDirection.ltr,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < tokens.length; i++)
                  _InteractiveHindiWord(
                    token: tokens[i],
                    fontSize: hindiFontSize,
                    palette: palette,
                    showDottedUnderline: hasHint(tokens, i),
                    onLookup: () => onWordTriggered(tokens, i),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InteractiveHindiWord extends StatefulWidget {
  const _InteractiveHindiWord({
    required this.token,
    required this.fontSize,
    required this.palette,
    required this.showDottedUnderline,
    required this.onLookup,
  });

  final String token;
  final double fontSize;
  final ReaderColorPalette palette;
  final bool showDottedUnderline;
  final VoidCallback onLookup;

  @override
  State<_InteractiveHindiWord> createState() => _InteractiveHindiWordState();
}

class _InteractiveHindiWordState extends State<_InteractiveHindiWord> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDesktop = isDesktopPlatform;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onLookup,
        onSecondaryTapUp: isDesktop ? (_) => widget.onLookup() : null,
        onLongPress: widget.onLookup,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
          decoration: BoxDecoration(
            color: _hovered
                ? widget.palette.accent.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            widget.token,
            style: TextStyle(
              fontFamily: AppConstants.hindiFontFamily,
              fontSize: widget.fontSize,
              height: 1.55,
              color: widget.palette.hindiInk,
              decoration: widget.showDottedUnderline
                  ? TextDecoration.underline
                  : TextDecoration.none,
              decorationStyle: TextDecorationStyle.dotted,
              decorationColor: widget.palette.hintUnderline,
              decorationThickness: 1.6,
            ),
          ),
        ),
      ),
    );
  }
}
