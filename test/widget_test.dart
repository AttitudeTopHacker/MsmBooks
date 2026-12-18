import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:msm_books/app.dart';
import 'package:msm_books/data/local/app_database.dart';
import 'package:msm_books/data/local/reader_preferences.dart';
import 'package:msm_books/features/auth/auth_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    await tester.pumpAndSettle();

    expect(find.text('MsmBooks'), findsOneWidget);
    expect(find.text('Load Offline Sample Book'), findsOneWidget);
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

    await tester.tap(find.text('Load Offline Sample Book'));
    await tester.pumpAndSettle();

    expect(find.text('सर्दियों की शाम (ऑफ़लाइन नमूना)'), findsOneWidget);
    expect(find.text('1 Page'), findsOneWidget);

    await tester.tap(find.text('सर्दियों की शाम (ऑफ़लाइन नमूना)'));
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
    expect(find.text('سردیوں کی ایک خاموش شام تھی۔'), findsOneWidget);

    await tester.tap(find.byKey(const Key('hide_hindi_switch')));
    await tester.pumpAndSettle();
    expect(find.text('ख़ामोश'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paper'));
    await tester.pumpAndSettle();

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
}
