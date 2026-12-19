import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/core/config/app_config.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/core/widgets/app_error_page.dart';
import 'package:msm_books/core/widgets/glass_card.dart';
import 'package:msm_books/core/widgets/shimmer.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/data/remote/supabase_auth_service.dart';
import 'package:msm_books/features/auth/auth_providers.dart';
import 'package:msm_books/features/auth/google_sign_in_sheet.dart';
import 'package:msm_books/features/library/library_providers.dart';
import 'package:msm_books/features/reader/reader_screen.dart';

class PublicLibraryScreen extends ConsumerStatefulWidget {
  const PublicLibraryScreen({
    super.key,
    this.onOpenCreatorTab,
  });

  final VoidCallback? onOpenCreatorTab;

  @override
  ConsumerState<PublicLibraryScreen> createState() =>
      _PublicLibraryScreenState();
}

class _PublicLibraryScreenState extends ConsumerState<PublicLibraryScreen>
    with SingleTickerProviderStateMixin {
  static const Object _searchTapGroupId = 'library_mobile_search';

  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  late final AnimationController _searchAnimController;
  late final CurvedAnimation _searchCurve;
  bool _mobileSearchOpen = false;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(librarySearchQueryProvider),
    );
    _searchFocusNode = FocusNode();
    _searchAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      reverseDuration: const Duration(milliseconds: 190),
    );
    _searchCurve = CurvedAnimation(
      parent: _searchAnimController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _searchAnimController.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _searchCurve.dispose();
    _searchAnimController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _openMobileSearch() {
    setState(() => _mobileSearchOpen = true);
    _searchAnimController.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _mobileSearchOpen) {
        _searchFocusNode.requestFocus();
      }
    });
  }

  void _closeMobileSearch({bool clearQuery = false}) {
    _searchFocusNode.unfocus();
    if (clearQuery) {
      _searchController.clear();
      ref.read(librarySearchQueryProvider.notifier).state = '';
    }
    if (_mobileSearchOpen) {
      setState(() => _mobileSearchOpen = false);
      _searchAnimController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final booksAsync = ref.watch(publishedBooksProvider);
    final syncState = ref.watch(syncStatusProvider);
    final query = ref.watch(librarySearchQueryProvider);
    final glossaryCount = ref.watch(glossaryCountProvider).valueOrNull ?? 0;
    final authUser = ref.watch(authUserProvider).valueOrNull;
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final isCompact = MediaQuery.sizeOf(context).width < 760;
    final isTabVisible = TickerMode.valuesOf(context).enabled;

    ref.listen<AsyncValue<String?>>(syncStatusProvider, (prev, next) {
      if (next.hasError && next.error != null) {
        presentOperationError(
          context,
          next.error!,
          onRetry: () => ref.read(syncStatusProvider.notifier).syncLibrary(),
        );
      }
    });

    final Widget searchField = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: TapRegion(
            groupId: _searchTapGroupId,
            onTapOutside: (_) {
              if (isCompact &&
                  _mobileSearchOpen &&
                  _searchController.text.trim().isEmpty) {
                _closeMobileSearch();
              }
            },
            child: TextField(
              key: const Key('library_search_field'),
              controller: _searchController,
              focusNode: _searchFocusNode,
              onChanged: (val) =>
                  ref.read(librarySearchQueryProvider.notifier).state = val,
              decoration: InputDecoration(
                hintText: 'Search Urdu / Hindi books...',
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: palette.goldAccent,
                ),
                suffixIcon: (query.isNotEmpty || (isCompact && _mobileSearchOpen))
                    ? IconButton(
                        key: const Key('library_search_clear_btn'),
                        tooltip: isCompact ? 'Close search' : 'Clear search',
                        onPressed: () {
                          if (query.isNotEmpty) {
                            _searchController.clear();
                            ref.read(librarySearchQueryProvider.notifier).state =
                                '';
                            if (isCompact && !_searchFocusNode.hasFocus) {
                              _closeMobileSearch();
                            }
                          } else if (isCompact) {
                            _closeMobileSearch();
                          }
                        },
                        icon: Icon(
                          Icons.close_rounded,
                          size: 19,
                          color: palette.mutedInk,
                        ),
                      )
                    : null,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return PopScope(
      canPop: !(isCompact && _mobileSearchOpen && isTabVisible),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && isCompact && _mobileSearchOpen) {
          _closeMobileSearch(clearQuery: true);
        }
      },
      child: Scaffold(
        body: PremiumBackdrop(
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                // Windows 12 style floating acrylic top bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1120),
                      child: GlassCard(
                        borderRadius: 18,
                        blurSigma: 20,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    palette.spineStart,
                                    palette.spineEnd,
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: palette.goldAccent
                                      .withValues(alpha: 0.50),
                                ),
                              ),
                              child: Icon(
                                Icons.menu_book_rounded,
                                size: 20,
                                color: palette.goldAccent,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        AppConstants.appName,
                                        maxLines: 1,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.3,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      const Flexible(
                                        child: OrganizationShimmerBadge(
                                          fontSize: 9.0,
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    'Books • $glossaryCount Glossary ${glossaryCount == 1 ? 'Word' : 'Words'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: palette.mutedInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isCompact) ...[
                              TapRegion(
                                groupId: _searchTapGroupId,
                                child: Tooltip(
                                  message: _mobileSearchOpen
                                      ? 'Hide search'
                                      : 'Search books',
                                  child: InkWell(
                                    key: const Key('mobile_search_toggle_btn'),
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: () {
                                      if (_mobileSearchOpen) {
                                        _closeMobileSearch(clearQuery: true);
                                      } else {
                                        _openMobileSearch();
                                      }
                                    },
                                    child: Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _mobileSearchOpen
                                            ? palette.goldAccent
                                                .withValues(alpha: 0.18)
                                            : Colors.white
                                                .withValues(alpha: 0.06),
                                        border: Border.all(
                                          color: _mobileSearchOpen
                                              ? palette.goldAccent
                                                  .withValues(alpha: 0.60)
                                              : Colors.white
                                                  .withValues(alpha: 0.14),
                                        ),
                                      ),
                                      child: Icon(
                                        Icons.search_rounded,
                                        size: 20,
                                        color: palette.goldAccent,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            _HeaderProfileButton(
                              user: authUser,
                              onOpenAccountDialog: () => _showAccountModal(
                                context,
                                ref,
                                authUser,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (!isCompact)
                  searchField
                else if (_mobileSearchOpen ||
                    !_searchAnimController.isDismissed)
                  ClipRect(
                    child: SizeTransition(
                      sizeFactor: _searchCurve,
                      alignment: Alignment.topCenter,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, -0.35),
                          end: Offset.zero,
                        ).animate(_searchCurve),
                        child: FadeTransition(
                          opacity: _searchCurve,
                          child: searchField,
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 6),
                if (syncState.isLoading &&
                    (booksAsync.valueOrNull?.isNotEmpty ?? false))
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1120),
                      child: const UploadProgressCard(
                        stage: 'Syncing Library & Glossary...',
                        detail: 'Checking Supabase for newly published books',
                        margin: EdgeInsets.fromLTRB(16, 0, 16, 10),
                      ),
                    ),
                  ),
              Expanded(
                child: booksAsync.when(
                  loading: () => const BookCardShimmerGrid(),
                  error: (err, _) => AppErrorView(
                    error: err,
                    onRetry: () => ref.invalidate(publishedBooksProvider),
                  ),
                  data: (books) {
                    if (books.isEmpty && syncState.isLoading) {
                      return const BookCardShimmerGrid();
                    }
                    final filtered = query.trim().isEmpty
                        ? books
                        : books.where((b) {
                            final q = query.trim().toLowerCase();
                            return b.titleHindi.toLowerCase().contains(q) ||
                                (b.titleUrdu?.toLowerCase().contains(q) ??
                                    false) ||
                                (b.ownerName?.toLowerCase().contains(q) ??
                                    false);
                          }).toList();

                    if (filtered.isEmpty) {
                      return _EmptyLibraryView(
                        hasAnyBooks: books.isNotEmpty,
                        onSync: AppConfig.isSupabaseConfigured
                            ? () => ref
                                .read(syncStatusProvider.notifier)
                                .syncLibrary()
                            : null,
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
                            child: RefreshIndicator(
                              onRefresh: () => ref
                                  .read(syncStatusProvider.notifier)
                                  .syncLibrary(),
                              child: GridView.builder(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 4, 16, 28),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: crossAxisCount,
                                  crossAxisSpacing: 16,
                                  mainAxisSpacing: 16,
                                  mainAxisExtent: 224,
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
                                                .read(
                                                  syncStatusProvider.notifier,
                                                )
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
        ),
      ),
    ),
    );
  }

  void _showAccountModal(
    BuildContext context,
    WidgetRef ref,
    GoogleAuthUser? user,
  ) {
    if (user == null) {
      showDialog<void>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.72),
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: const RoundedRectangleBorder(side: BorderSide.none),
          insetPadding: const EdgeInsets.all(24),
          child: GoogleSignInCard(
            title: 'Sign in with Google',
            subtitle:
                'Sign in with Google to sync your profile, create drafts, and publish Urdu-to-Hindi books.',
            isDialog: true,
            onClose: () {
              if (ctx.mounted) {
                Navigator.of(ctx).maybePop();
              }
            },
          ),
        ),
      );
      return;
    }

    final palette = AppPalette.of(context);
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ProfileAvatarCircle(user: user, size: 64),
                const SizedBox(height: 12),
                Text(
                  user.displayName ?? 'Google Account',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (user.email != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    user.email!,
                    style: TextStyle(fontSize: 13, color: palette.mutedInk),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          widget.onOpenCreatorTab?.call();
                        },
                        child: const Text('My Drafts'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          Navigator.of(ctx).pop();
                          await ref
                              .read(authActionControllerProvider.notifier)
                              .signOut();
                        },
                        child: const Text('Sign Out'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderProfileButton extends StatelessWidget {
  const _HeaderProfileButton({
    required this.user,
    required this.onOpenAccountDialog,
  });

  final GoogleAuthUser? user;
  final VoidCallback onOpenAccountDialog;

  @override
  Widget build(BuildContext context) {
    final tooltip = user != null
        ? (user!.displayName ?? user!.email ?? 'Signed in with Google')
        : 'Sign in with Google';
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onOpenAccountDialog,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: _ProfileAvatarCircle(user: user, size: 38),
        ),
      ),
    );
  }
}

class _ProfileAvatarCircle extends StatelessWidget {
  const _ProfileAvatarCircle({
    required this.user,
    required this.size,
  });

  final GoogleAuthUser? user;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final avatarUrl = user?.avatarUrl?.trim();
    final hasNetworkPhoto =
        avatarUrl != null && avatarUrl.isNotEmpty && avatarUrl.startsWith('http');

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.spineStart, palette.spineEnd],
        ),
        border: Border.all(
          color: user != null
              ? palette.emeraldAccent.withValues(alpha: 0.80)
              : palette.goldAccent.withValues(alpha: 0.55),
          width: 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: hasNetworkPhoto
          ? Image.network(
              avatarUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _DefaultAvatarFallback(user: user),
            )
          : _DefaultAvatarFallback(user: user),
    );
  }
}

class _DefaultAvatarFallback extends StatelessWidget {
  const _DefaultAvatarFallback({required this.user});

  final GoogleAuthUser? user;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final name = user?.displayName?.trim() ?? user?.email?.trim() ?? '';
    if (name.isNotEmpty) {
      return Center(
        child: Text(
          name.characters.first.toUpperCase(),
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: palette.goldAccent,
          ),
        ),
      );
    }
    return Icon(
      Icons.person_rounded,
      size: 20,
      color: palette.goldAccent,
    );
  }
}

/// Card Design E — Nested Glass Bookmark Card:
/// Outer frosted Windows-12 specular frame + nested inset glass container,
/// hanging golden bookmark ribbon, clean Urdu RTL + Hindi LTR stack, and
/// crisp bottom progress + `Read Now ->` footer.
class _PublishedBookCard extends StatefulWidget {
  const _PublishedBookCard({
    required this.book,
    required this.onOpen,
    this.onDownloadOffline,
  });

  final BookModel book;
  final VoidCallback onOpen;
  final VoidCallback? onDownloadOffline;

  @override
  State<_PublishedBookCard> createState() => _PublishedBookCardState();
}

class _PublishedBookCardState extends State<_PublishedBookCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final book = widget.book;
    final total = book.totalPages;
    final hasProgress = book.lastReadPage > 0 && total > 0;
    final progressRatio =
        hasProgress ? (book.lastReadPage / total).clamp(0.0, 1.0) : 0.0;
    final pct = (progressRatio * 100).round();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GlassCard(
        borderRadius: 24,
        blurSigma: 22,
        highlighted: _hovered,
        highlightColor: palette.goldAccent,
        onTap: widget.onOpen,
        padding: const EdgeInsets.all(10),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: _hovered ? 0.085 : 0.06),
                Colors.white.withValues(alpha: 0.015),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: _hovered ? 0.14 : 0.085),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 14),
                        child: _FluentStatusPill(
                          isSynced: book.isOfflineSynced,
                          label: book.isOfflineSynced
                              ? 'Offline Ready'
                              : '${book.cachedPagesCount}/$total Cached',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (widget.onDownloadOffline != null && !book.isOfflineSynced)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, right: 6),
                      child: IconButton(
                        tooltip: 'Sync book offline',
                        onPressed: widget.onDownloadOffline,
                        icon: Icon(
                          Icons.download_for_offline_outlined,
                          size: 19,
                          color: palette.emeraldAccent,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  // Hanging golden bookmark ribbon flush to top border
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
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFE7C278).withValues(alpha: 0.28),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Text(
                      '$total ${total == 1 ? 'Page' : 'Pages'}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1B1304),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (book.titleUrdu != null &&
                  book.titleUrdu!.trim().isNotEmpty) ...[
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
                const SizedBox(height: 6),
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
              if (book.ownerName != null &&
                  book.ownerName!.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Published by ${book.ownerName!.trim()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.15,
                    color: palette.mutedInk.withValues(alpha: 0.85),
                  ),
                ),
              ],
              const Spacer(),
              Divider(
                color: Colors.white.withValues(alpha: 0.10),
                height: 18,
              ),
              Row(
                children: [
                  Expanded(
                    child: RichText(
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      text: TextSpan(
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: palette.mutedInk,
                          fontSize: 12.5,
                        ),
                        children: [
                          TextSpan(
                            text: hasProgress
                                ? 'Page ${book.lastReadPage}/$total • '
                                : 'Progress: ',
                          ),
                          TextSpan(
                            text: '$pct%',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: palette.goldAccent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    hasProgress ? 'Continue →' : 'Read Now →',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: palette.emeraldAccent,
                    ),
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

class _FluentStatusPill extends StatelessWidget {
  const _FluentStatusPill({
    required this.isSynced,
    required this.label,
  });

  final bool isSynced;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final dotColor = isSynced ? palette.emeraldAccent : palette.mutedInk;
    final fgColor = isSynced ? palette.successFg : palette.mutedInk;
    final bgColor =
        isSynced ? palette.successBg : Colors.white.withValues(alpha: 0.08);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6.5,
            height: 6.5,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
              boxShadow: isSynced
                  ? [
                      BoxShadow(
                        color: dotColor.withValues(alpha: 0.7),
                        blurRadius: 6,
                      ),
                    ]
                  : null,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: fgColor,
              ),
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
    this.onSync,
  });

  final bool hasAnyBooks;
  final VoidCallback? onSync;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: GlassCard(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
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
                  Icons.library_books_rounded,
                  size: 32,
                  color: palette.goldAccent,
                ),
              ),
              const SizedBox(height: 18),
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
                    : 'Sync with Supabase to download published Urdu-to-Hindi books for offline reading.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: palette.mutedInk,
                  height: 1.45,
                ),
                textAlign: TextAlign.center,
              ),
              if (!hasAnyBooks && onSync != null) ...[
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: onSync,
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text('Sync Published Books'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
