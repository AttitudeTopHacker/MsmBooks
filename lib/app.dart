import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/core/config/app_config.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/core/widgets/shimmer.dart';
import 'package:msm_books/features/creator/creator_dashboard_screen.dart';
import 'package:msm_books/features/library/library_providers.dart';
import 'package:msm_books/features/library/offline_glossary_screen.dart';
import 'package:msm_books/features/library/public_library_screen.dart';
import 'package:msm_books/features/splash/splash_screen.dart';

class MsmBooksApp extends ConsumerStatefulWidget {
  const MsmBooksApp({
    super.key,
    this.showSplash = true,
  });

  final bool showSplash;

  @override
  ConsumerState<MsmBooksApp> createState() => _MsmBooksAppState();
}

class _MsmBooksAppState extends ConsumerState<MsmBooksApp> {
  late bool _showingSplash = widget.showSplash;
  Timer? _splashTimer;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (AppConfig.isSupabaseConfigured) {
        ref.read(syncStatusProvider.notifier).syncLibrary(silent: true);
      }
    });
    if (_showingSplash) {
      final delay = isRunningInWidgetTest
          ? const Duration(milliseconds: 220)
          : const Duration(milliseconds: 1350);
      _splashTimer = Timer(delay, () {
        if (mounted) {
          setState(() => _showingSplash = false);
        }
      });
    }
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 380),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: _showingSplash
            ? const SplashScreen()
            : const MsmBooksHomeShell(),
      ),
    );
  }
}

class MsmBooksHomeShell extends ConsumerStatefulWidget {
  const MsmBooksHomeShell({super.key});

  @override
  ConsumerState<MsmBooksHomeShell> createState() => _MsmBooksHomeShellState();
}

class _MsmBooksHomeShellState extends ConsumerState<MsmBooksHomeShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final screens = [
      PublicLibraryScreen(
        onOpenCreatorTab: () => setState(() => _selectedIndex = 1),
      ),
      const CreatorDashboardScreen(),
      const OfflineGlossaryScreen(),
    ];

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final useRail = constraints.maxWidth >= 760;

        if (useRail) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: _selectedIndex < 2 ? _selectedIndex : null,
                  onDestinationSelected: (idx) =>
                      setState(() => _selectedIndex = idx),
                  labelType: NavigationRailLabelType.all,
                  leading: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [palette.spineStart, palette.spineEnd],
                        ),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: palette.goldAccent.withValues(alpha: 0.55),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: palette.goldAccent.withValues(alpha: 0.14),
                            blurRadius: 14,
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.auto_stories_rounded,
                        color: palette.goldAccent,
                      ),
                    ),
                  ),
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.library_books_outlined),
                      selectedIcon: Icon(Icons.library_books_rounded),
                      label: Text('Library'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.edit_note_outlined),
                      selectedIcon: Icon(Icons.edit_note_rounded),
                      label: Text('My Drafts'),
                    ),
                  ],
                  // Offline Glossary pinned at the bottom of the rail
                  trailing: Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: Tooltip(
                          message: 'Offline Glossary',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => setState(() => _selectedIndex = 2),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: _selectedIndex == 2
                                    ? palette.draftBg
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _selectedIndex == 2
                                        ? Icons.auto_stories_rounded
                                        : Icons.auto_stories_outlined,
                                    color: _selectedIndex == 2
                                        ? palette.goldAccent
                                        : palette.mutedInk,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Glossary',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: _selectedIndex == 2
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: _selectedIndex == 2
                                          ? palette.goldAccent
                                          : palette.mutedInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: IndexedStack(
                    index: _selectedIndex,
                    children: screens,
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          body: IndexedStack(
            index: _selectedIndex,
            children: screens,
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (idx) =>
                setState(() => _selectedIndex = idx),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.library_books_outlined),
                selectedIcon: Icon(Icons.library_books_rounded),
                label: 'Library',
              ),
              NavigationDestination(
                icon: Icon(Icons.edit_note_outlined),
                selectedIcon: Icon(Icons.edit_note_rounded),
                label: 'My Drafts',
              ),
              NavigationDestination(
                icon: Icon(Icons.auto_stories_outlined),
                selectedIcon: Icon(Icons.auto_stories_rounded),
                label: 'Glossary',
              ),
            ],
          ),
        );
      },
    );
  }
}
