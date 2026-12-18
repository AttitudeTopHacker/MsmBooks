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
}
