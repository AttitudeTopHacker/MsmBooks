import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/core/config/app_config.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/features/auth/auth_providers.dart';
import 'package:msm_books/features/creator/creator_dashboard_screen.dart';
import 'package:msm_books/features/library/library_providers.dart';
import 'package:msm_books/features/library/public_library_screen.dart';

class MsmBooksApp extends ConsumerStatefulWidget {
  const MsmBooksApp({super.key});

  @override
  ConsumerState<MsmBooksApp> createState() => _MsmBooksAppState();
}

class _MsmBooksAppState extends ConsumerState<MsmBooksApp> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (AppConfig.isSupabaseConfigured) {
        ref.read(syncStatusProvider.notifier).syncLibrary();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const MsmBooksHomeShell(),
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
    final authUser = ref.watch(authUserProvider).valueOrNull;
    final screens = const [
      PublicLibraryScreen(),
      CreatorDashboardScreen(),
    ];

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final useRail = constraints.maxWidth >= 760;

        if (useRail) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: (idx) =>
                      setState(() => _selectedIndex = idx),
                  labelType: NavigationRailLabelType.all,
                  leading: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Column(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.auto_stories_rounded,
                            color: Theme.of(context)
                                .colorScheme
                                .onPrimaryContainer,
                          ),
                        ),
                      ],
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
                  trailing: Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Tooltip(
                          message: authUser != null
                              ? (authUser.email ?? 'Signed in with Google')
                              : 'Creator Google Sign-In',
                          child: IconButton(
                            onPressed: () =>
                                setState(() => _selectedIndex = 1),
                            icon: Icon(
                              authUser != null
                                  ? Icons.verified_user_rounded
                                  : Icons.account_circle_outlined,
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
            ],
          ),
        );
      },
    );
  }
}
