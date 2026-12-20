import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:msm_books/app.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/core/utils/json_import_validator.dart';
import 'package:msm_books/core/widgets/app_error_page.dart';
import 'package:msm_books/core/widgets/shimmer.dart';
import 'package:msm_books/data/local/app_database.dart';
import 'package:msm_books/data/local/reader_preferences.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/data/models/page_model.dart';
import 'package:msm_books/data/models/word_meaning_model.dart';
import 'package:msm_books/features/auth/auth_providers.dart';
import 'package:msm_books/features/library/library_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

Future<void> _seedUserPublishedBook(AppDatabase db) async {
  const bookId = '00000000-0000-4000-8000-000000000101';
  const uuid = Uuid();
  final now = DateTime.now().toUtc();
  final payload = JsonImportValidator.validateAndParse(
    JsonImportValidator.sampleImportJson,
  );

  await db.upsertBooks([
    BooksCompanion.insert(
      id: bookId,
      ownerId: 'b0b7f827-b306-4418-a8f2-d1c891de8463',
      ownerName: const Value('Mohd Salman (Movin)'),
      titleUrdu: const Value('سردیوں کی شام'),
      titleHindi: 'सर्दियों की शाम',
      status: const Value('published'),
      totalPages: Value(payload.pages.length),
      createdAt: now,
      updatedAt: now,
      pendingSync: const Value(false),
    ),
  ]);

  await db.upsertBookPages(
    bookId,
    payload.pages
        .map(
          (p) => BookPageModel(
            id: uuid.v4(),
            bookId: bookId,
            pageNumber: p.pageNumber,
            lines: p.lines,
            updatedAt: now,
            pendingSync: false,
          ),
        )
        .toList(),
    updateBookTotalLocally: true,
  );

  await db.upsertWordMeaningsBatch(
    payload.glossary
        .map(
          (g) => WordMeaningModel(
            id: uuid.v4(),
            word: g.word,
            searchKey: g.searchKey,
            isPhrase: g.isPhrase,
            relatedWords: g.relatedWords,
            updatedAt: now,
            pendingSync: false,
          ),
        )
        .toList(),
  );
}

Future<void> _disposeTreeAndDb(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 20));
  await tester.runAsync(() => db.close());
}

void main() {
  testWidgets('MsmBooks shows library, loads sample book, opens reader & lookup',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          readerPreferencesStoreProvider
              .overrideWithValue(ReaderPreferencesStore(prefs)),
        ],
        child: const MsmBooksApp(),
      ),
    );

    // Frame 0 renders themed SplashScreen with shimmering organisation text
    expect(find.byKey(const Key('msmbooks_splash_screen')), findsOneWidget);
    expect(find.text(AppConstants.organization), findsOneWidget);

    await tester.pumpAndSettle();

    expect(find.byKey(const Key('msmbooks_splash_screen')), findsNothing);
    expect(find.text('MsmBooks'), findsOneWidget);
    expect(find.text(AppConstants.organization), findsOneWidget);
    expect(find.text('Books • 0 Glossary Words'), findsOneWidget);
    expect(find.text('No published books cached yet'), findsOneWidget);
    expect(find.text('Load Offline Sample Book'), findsNothing);
    // Top bar has default profile icon and no sync/glossary clutter
    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
    expect(find.byIcon(Icons.sync_rounded), findsNothing);
    expect(find.text('Dismiss'), findsNothing);

    // Bottom Glossary navigation opens Offline Hindi Glossary screen
    await tester.tap(find.text('Glossary'));
    await tester.pumpAndSettle();
    expect(find.text('Offline Hindi Glossary'), findsOneWidget);

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();

    await _seedUserPublishedBook(db);
    await tester.pumpAndSettle();

    expect(find.text('Books • 5 Glossary Words'), findsOneWidget);
    expect(find.text('सर्दियों की शाम'), findsOneWidget);
    expect(find.text('Published by Mohd Salman (Movin)'), findsOneWidget);
    final ownerText = tester.widget<Text>(
      find.text('Published by Mohd Salman (Movin)'),
    );
    expect(ownerText.style?.fontSize, 10.5);
    expect(find.text('1 Page'), findsOneWidget);

    await tester.tap(find.text('सर्दियों की शाम'));
    await tester.pumpAndSettle();

    expect(find.text('Page 1'), findsOneWidget);
    expect(find.text('ख़ामोश'), findsOneWidget);

    await tester.longPress(find.text('ख़ामोश'));
    await tester.pumpAndSettle();

    expect(find.text('शांत'), findsOneWidget);
    expect(find.text('चुपचाप'), findsOneWidget);
    expect(find.text('Copy Word'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();

    // Verify Reading Comfort modal opens cleanly with Paper/Light/Dark,
    // independent Urdu/Hindi font controls, and Hide Hindi toggle
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Reading Comfort'), findsOneWidget);
    expect(find.text('Urdu Font (100%)'), findsOneWidget);
    expect(find.text('Hindi Font (100%)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('hindi_font_dec')));
    await tester.pumpAndSettle();
    expect(find.text('Hindi Font (90%)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('hindi_font_inc')));
    await tester.pumpAndSettle();
    expect(find.text('Hindi Font (100%)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('hide_hindi_switch')));
    await tester.pumpAndSettle();
    expect(find.text('ख़ामोश'), findsNothing);
    expect(find.textContaining('سردیوں کی ایک خاموش شام تھی۔'), findsOneWidget);
    expect(find.text('Only Urdu (Paragraph) active'), findsOneWidget);

    await tester.tap(find.byKey(const Key('hide_hindi_switch')));
    await tester.pumpAndSettle();
    expect(find.text('ख़ामोश'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paper'));
    await tester.pumpAndSettle();

    // Dismiss Reading Comfort modal to test icon-only AppBar mode switcher + paragraph views
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    // Nav bar shows icon only (no 'Urdu + Hindi' text label crowding AppBar)
    expect(find.byKey(const Key('reader_view_mode_btn')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Urdu + Hindi'),
      ),
      findsNothing,
    );

    // Cycle to Only Hindi -> renders paragraph (no line cards) + active toast
    await tester.tap(find.byKey(const Key('reader_view_mode_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Only Hindi (Paragraph) active'), findsOneWidget);
    expect(
      find.textContaining('सर्दियों की एक ख़ामोश शाम थी। बाहर हल्की'),
      findsOneWidget,
    );

    // Cycle to Only Urdu -> renders Urdu paragraph + active toast
    await tester.tap(find.byKey(const Key('reader_view_mode_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Only Urdu (Paragraph) active'), findsOneWidget);
    expect(find.textContaining('سردیوں کی ایک خاموش شام تھی۔'), findsOneWidget);

    // Cycle back to Urdu + Hindi Cards
    await tester.tap(find.byKey(const Key('reader_view_mode_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Urdu + Hindi (Cards) active'), findsOneWidget);
    expect(find.text('ख़ामोश'), findsOneWidget);

    await _disposeTreeAndDb(tester, db);
  });

  testWidgets('Creator tab uses Google-only sign-in without password inputs',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          readerPreferencesStoreProvider
              .overrideWithValue(ReaderPreferencesStore(prefs)),
        ],
        child: const MsmBooksApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('My Drafts'));
    await tester.pumpAndSettle();

    expect(find.text('Creator Sign-In'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(TextFormField), findsNothing);

    await _disposeTreeAndDb(tester, db);
  });

  testWidgets('Library profile icon opens compact borderless Sign-In dialog',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          readerPreferencesStoreProvider
              .overrideWithValue(ReaderPreferencesStore(prefs)),
        ],
        child: const MsmBooksApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.person_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Sign in with Google'), findsOneWidget);
    final dialog = tester.widget<Dialog>(find.byType(Dialog));
    expect(dialog.shape, const RoundedRectangleBorder(side: BorderSide.none));

    final dialogSize = tester.getSize(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(ConstrainedBox),
      ).first,
    );
    expect(dialogSize.width, lessThanOrEqualTo(440));
    expect(dialogSize.height, lessThan(450));

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Sign in with Google'), findsNothing);

    await _disposeTreeAndDb(tester, db);
  });

  testWidgets(
      'Mobile library shows search icon next to profile, slides open/auto-hides & handles Back',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          readerPreferencesStoreProvider
              .overrideWithValue(ReaderPreferencesStore(prefs)),
        ],
        child: const MsmBooksApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Initially hidden on mobile; search icon visible beside profile avatar,
    // and compact org shimmer stays inline on the same navbar line (no wrap).
    expect(find.byKey(const Key('mobile_search_toggle_btn')), findsOneWidget);
    expect(find.byKey(const Key('library_search_field')), findsNothing);
    expect(
      (tester.getCenter(find.text(AppConstants.organization)).dy -
              tester.getCenter(find.text(AppConstants.appName)).dy)
          .abs(),
      lessThan(4.0),
    );

    // Tap search icon -> slides open search field below navbar
    await tester.tap(find.byKey(const Key('mobile_search_toggle_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('library_search_field')), findsOneWidget);

    // Tap outside when empty -> auto-hides search bar
    await tester.tap(find.text('MsmBooks'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('library_search_field')), findsNothing);

    // Re-open, type text, press system Back -> collapses search bar & clears text
    await tester.tap(find.byKey(const Key('mobile_search_toggle_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('library_search_field')),
      'सर्दियों',
    );
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('library_search_field')), findsNothing);

    await _disposeTreeAndDb(tester, db);
  });

  testWidgets(
      'PublicLibrary displays BookCardShimmerGrid while loading and hides after data',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    final controller = StreamController<List<BookModel>>();
    addTearDown(controller.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          readerPreferencesStoreProvider
              .overrideWithValue(ReaderPreferencesStore(prefs)),
          publishedBooksProvider.overrideWith((ref) => controller.stream),
        ],
        child: const MsmBooksApp(showSplash: false),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('book_card_shimmer_grid')), findsOneWidget);

    final now = DateTime.now().toUtc();
    controller.add([
      BookModel(
        id: 'shimmer-done-1',
        ownerId: 'u-1',
        ownerName: 'Mohd Salman (Movin)',
        titleHindi: 'उम्मीद की किरण',
        status: BookStatus.published,
        totalPages: 1,
        createdAt: now,
        updatedAt: now,
      ),
    ]);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('book_card_shimmer_grid')), findsNothing);
    expect(find.text('उम्मीद की किरण'), findsOneWidget);
    expect(find.text('Published by Mohd Salman (Movin)'), findsOneWidget);

    await _disposeTreeAndDb(tester, db);
  });

  testWidgets(
      'UploadProgressCard shows stage, detail, percentage, and determinate progress',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: UploadProgressCard(
            stage: 'Uploading Pages',
            detail: 'Batch 1/2 (15 of 20 pages)',
            fraction: 0.65,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Uploading Pages'), findsOneWidget);
    expect(find.text('Batch 1/2 (15 of 20 pages)'), findsOneWidget);
    expect(find.text('65%'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, closeTo(0.65, 0.001));
  });

  testWidgets(
      'AppErrorPage classifies and renders 500 Server Error & Authorization Denied',
      (tester) async {
    var retryCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Column(
              children: [
                ElevatedButton(
                  onPressed: () => presentOperationError(
                    ctx,
                    const PostgrestException(
                      message: 'Internal server error',
                      code: '500',
                    ),
                    onRetry: () async => retryCalls++,
                  ),
                  child: const Text('Trigger 500'),
                ),
                ElevatedButton(
                  onPressed: () => presentOperationError(
                    ctx,
                    const AuthException(
                      'access_denied: Google sign-in denied by policy',
                      statusCode: '403',
                    ),
                    onSignIn: () async {},
                  ),
                  child: const Text('Trigger Denied'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Trigger 500'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_error_page')), findsOneWidget);
    expect(find.text('HTTP 500 • SERVER ERROR'), findsOneWidget);
    expect(find.text('Internal Server Error'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(retryCalls, 1);

    await tester.tap(find.text('Trigger Denied'));
    await tester.pumpAndSettle();
    expect(find.text('AUTH • AUTHORIZATION DENIED'), findsOneWidget);
    expect(find.text('Authorization Denied'), findsOneWidget);
    expect(find.text('Sign In Again'), findsOneWidget);
  });

  testWidgets('AppErrorPage renders Use Browser Sign-In fallback button when provided',
      (tester) async {
    var browserFallbackCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: AppErrorPage(
          error: const AuthException('Google Credential Manager failed: [28444]'),
          onSignIn: () async {},
          onBrowserSignIn: () async => browserFallbackCalls++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Use Browser Sign-In'), findsOneWidget);
    await tester.tap(find.text('Use Browser Sign-In'));
    await tester.pumpAndSettle();
    expect(browserFallbackCalls, 1);
  });
}
