import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:msm_books/core/utils/json_import_validator.dart';
import 'package:msm_books/data/local/app_database.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/data/remote/supabase_sync_service.dart';
import 'package:msm_books/features/auth/auth_providers.dart';
import 'package:msm_books/features/library/library_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String _fakeJwt(String userId) {
  String b64(Map<String, Object?> payload) => base64Url
      .encode(utf8.encode(jsonEncode(payload)))
      .replaceAll('=', '');

  final header = b64({'alg': 'HS256', 'typ': 'JWT'});
  final exp = DateTime.now()
      .toUtc()
      .add(const Duration(hours: 2))
      .millisecondsSinceEpoch ~/
      1000;
  final body = b64({
    'sub': userId,
    'aud': 'authenticated',
    'role': 'authenticated',
    'email': 'creator@example.com',
    'exp': exp,
  });
  return '$header.$body.test_signature';
}

void main() {
  group('Offline/Online Sync & API Roundtrip', () {
    late AppDatabase db;
    late HttpServer server;
    late List<Map<String, dynamic>> remoteBooks;
    late List<Map<String, dynamic>> remotePages;
    late List<Map<String, dynamic>> remoteGlossary;
    late List<String> recordedRequests;
    late bool simulateServerDown;
    late bool blockWritesTemporarily;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      remoteBooks = [];
      remotePages = [];
      remoteGlossary = [];
      recordedRequests = [];
      simulateServerDown = false;
      blockWritesTemporarily = false;

      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final rawBody = await utf8.decoder.bind(request).join();
        final path = request.uri.path;
        recordedRequests.add('${request.method} ${request.uri}');

        if (simulateServerDown) {
          request.response.statusCode = HttpStatus.serviceUnavailable;
          request.response.write('{"message":"offline"}');
          await request.response.close();
          return;
        }

        request.response.headers.contentType = ContentType.json;

        if (path == '/auth/v1/user') {
          request.response.write(
            jsonEncode({
              'id': 'user-1',
              'aud': 'authenticated',
              'role': 'authenticated',
              'email': 'creator@example.com',
              'app_metadata': {'provider': 'google'},
              'user_metadata': {'full_name': 'Creator User'},
              'created_at': '2026-01-01T00:00:00.000Z',
            }),
          );
          await request.response.close();
          return;
        }

        if (path == '/auth/v1/token') {
          request.response.write(
            jsonEncode({
              'access_token': _fakeJwt('user-1'),
              'token_type': 'bearer',
              'expires_in': 7200,
              'refresh_token': 'refresh-token-1',
              'user': {
                'id': 'user-1',
                'aud': 'authenticated',
                'role': 'authenticated',
                'email': 'creator@example.com',
                'app_metadata': {'provider': 'google'},
                'user_metadata': {'full_name': 'Creator User'},
                'created_at': '2026-01-01T00:00:00.000Z',
              },
            }),
          );
          await request.response.close();
          return;
        }

        if (path == '/rest/v1/books') {
          if (request.method == 'GET') {
            final eqId = request.uri.queryParameters['id'];
            var rows = remoteBooks;
            if (eqId != null && eqId.startsWith('eq.')) {
              final targetId = eqId.substring(3);
              rows = rows.where((r) => r['id'] == targetId).toList();
              final accept = request.headers.value('accept') ?? '';
              if (accept.contains('vnd.pgrst.object+json') ||
                  request.uri.queryParameters['limit'] == '1') {
                request.response.write(
                  jsonEncode(rows.isEmpty ? null : rows.first),
                );
                await request.response.close();
                return;
              }
            }
            request.response.write(jsonEncode(rows));
            await request.response.close();
            return;
          }
          if (request.method == 'POST') {
            final body = jsonDecode(rawBody) as Map<String, dynamic>;
            final now = DateTime.now().toUtc().toIso8601String();
            final created = {
              'id': 'book-${remoteBooks.length + 1}',
              'owner_id': body['owner_id'] ?? 'user-1',
              'owner_name': body['owner_name'],
              'title_urdu': body['title_urdu'],
              'title_hindi': body['title_hindi'],
              'status': body['status'] ?? 'draft',
              'total_pages': 0,
              'created_at': now,
              'updated_at': now,
            };
            remoteBooks.add(created);
            request.response.statusCode = HttpStatus.created;
            request.response.write(jsonEncode(created));
            await request.response.close();
            return;
          }
          if (request.method == 'PATCH') {
            final eqId = request.uri.queryParameters['id']?.substring(3);
            final body = jsonDecode(rawBody) as Map<String, dynamic>;
            final idx = remoteBooks.indexWhere((b) => b['id'] == eqId);
            if (idx >= 0) {
              remoteBooks[idx] = {
                ...remoteBooks[idx],
                ...body,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              };
              request.response.write(jsonEncode(remoteBooks[idx]));
            } else {
              request.response.statusCode = HttpStatus.notFound;
              request.response.write('{}');
            }
            await request.response.close();
            return;
          }
          if (request.method == 'DELETE') {
            final eqId = request.uri.queryParameters['id']?.substring(3);
            remoteBooks.removeWhere((b) => b['id'] == eqId);
            remotePages.removeWhere((p) => p['book_id'] == eqId);
            request.response.statusCode = HttpStatus.noContent;
            await request.response.close();
            return;
          }
        }

        if (path == '/rest/v1/pages') {
          if (request.method == 'GET') {
            final eqBookId = request.uri.queryParameters['book_id']?.substring(3);
            final gteUpdatedAt =
                request.uri.queryParameters['updated_at']?.substring(4);
            var rows = remotePages
                .where((p) => eqBookId == null || p['book_id'] == eqBookId)
                .toList();
            if (gteUpdatedAt != null) {
              final cutoff = DateTime.parse(gteUpdatedAt).toUtc();
              rows = rows
                  .where(
                    (p) => !DateTime.parse(p['updated_at'] as String)
                        .toUtc()
                        .isBefore(cutoff),
                  )
                  .toList();
            }
            request.response.write(jsonEncode(rows));
            await request.response.close();
            return;
          }
          if (request.method == 'POST') {
            final incoming = (jsonDecode(rawBody) as List<dynamic>)
                .cast<Map<String, dynamic>>();
            final now = DateTime.now().toUtc().toIso8601String();
            final saved = <Map<String, dynamic>>[];
            for (final item in incoming) {
              final existingIdx = remotePages.indexWhere(
                (p) =>
                    p['book_id'] == item['book_id'] &&
                    p['page_number'] == item['page_number'],
              );
              final row = {
                'id': existingIdx >= 0
                    ? remotePages[existingIdx]['id']
                    : 'page-${remotePages.length + 1}',
                'book_id': item['book_id'],
                'page_number': item['page_number'],
                'lines': item['lines'],
                'updated_at': now,
              };
              if (existingIdx >= 0) {
                remotePages[existingIdx] = row;
              } else {
                remotePages.add(row);
              }
              saved.add(row);
            }
            final bId = incoming.first['book_id'];
            final bIdx = remoteBooks.indexWhere((b) => b['id'] == bId);
            if (bIdx >= 0) {
              remoteBooks[bIdx]['total_pages'] =
                  remotePages.where((p) => p['book_id'] == bId).length;
              remoteBooks[bIdx]['updated_at'] = now;
            }
            request.response.statusCode = HttpStatus.created;
            request.response.write(jsonEncode(saved));
            await request.response.close();
            return;
          }
        }

        if (path == '/rest/v1/word_meanings') {
          final gteUpdatedAt =
              request.uri.queryParameters['updated_at']?.substring(4);
          var rows = remoteGlossary;
          if (gteUpdatedAt != null) {
            final cutoff = DateTime.parse(gteUpdatedAt).toUtc();
            rows = rows
                .where(
                  (w) => !DateTime.parse(w['updated_at'] as String)
                      .toUtc()
                      .isBefore(cutoff),
                )
                .toList();
          }
          request.response.write(jsonEncode(rows));
          await request.response.close();
          return;
        }

        if (path == '/rest/v1/rpc/upsert_word_meanings') {
          if (blockWritesTemporarily) {
            request.response.statusCode = HttpStatus.internalServerError;
            request.response.write('{"message":"temporary failure"}');
            await request.response.close();
            return;
          }
          final body = jsonDecode(rawBody) as Map<String, dynamic>;
          final entries = (body['entries'] as List<dynamic>)
              .cast<Map<String, dynamic>>();
          final now = DateTime.now().toUtc().toIso8601String();
          final returned = <Map<String, dynamic>>[];
          for (final entry in entries) {
            final idx = remoteGlossary.indexWhere(
              (g) => g['search_key'] == entry['search_key'],
            );
            final existingRelated = idx >= 0
                ? List<String>.from(remoteGlossary[idx]['related_words'] as List)
                : <String>[];
            final incomingRelated =
                List<String>.from(entry['related_words'] as List);
            final merged = <String>{...existingRelated, ...incomingRelated}
                .toList();
            final row = {
              'id': idx >= 0
                  ? remoteGlossary[idx]['id']
                  : 'word-${remoteGlossary.length + 1}',
              'word': entry['word'],
              'search_key': entry['search_key'],
              'is_phrase': entry['is_phrase'] ?? false,
              'related_words': merged,
              'updated_at': now,
            };
            if (idx >= 0) {
              remoteGlossary[idx] = row;
            } else {
              remoteGlossary.add(row);
            }
            returned.add(row);
          }
          request.response.write(jsonEncode(returned));
          await request.response.close();
          return;
        }

        request.response.statusCode = HttpStatus.notFound;
        request.response.write('{}');
        await request.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      await db.close();
    });

    test('silent offline startup preserves cached books and glossary without errors',
        () async {
      simulateServerDown = true;
      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'test-anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(client.dispose);

      final sync = SupabaseSyncService(db, client);
      final now = DateTime.now().toUtc();
      await db.upsertBooks([
        BooksCompanion.insert(
          id: 'cached-book-1',
          ownerId: 'user-1',
          ownerName: const Value('Mohd Salman (Movin)'),
          titleHindi: 'सर्दियों की शाम',
          status: const Value('published'),
          totalPages: const Value(1),
          createdAt: now,
          updatedAt: now,
          pendingSync: const Value(false),
        ),
      ]);
      await db.upsertSingleWordMeaning(
        word: 'ख़ामोश',
        relatedWords: ['शांत'],
      );

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          supabaseClientProvider.overrideWithValue(client),
          syncServiceProvider.overrideWithValue(sync),
        ],
      );
      addTearDown(container.dispose);

      final sub = container.listen(glossaryCountProvider, (_, _) {});
      addTearDown(sub.close);

      await container.read(syncStatusProvider.notifier).syncLibrary(silent: true);
      final syncState = container.read(syncStatusProvider);
      expect(syncState.hasError, isFalse);
      expect(
        syncState.valueOrNull,
        'Offline mode — showing cached library',
      );

      final books = await db.watchPublishedBooks().first;
      expect(books.length, 1);
      expect(books.first.ownerName, 'Mohd Salman (Movin)');

      final glossaryCount = await db.watchGlossaryCount().first;
      expect(glossaryCount, greaterThan(0));
    });

    test('syncs books, pages, page pruning, and offline->online glossary merges',
        () async {
      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'test-anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(client.dispose);

      final sync = SupabaseSyncService(db, client);

      // Seed remote published book + 2 pages + 1 glossary entry
      final now = DateTime.now().toUtc().toIso8601String();
      remoteBooks.add({
        'id': 'remote-book-1',
        'owner_id': 'other-user',
        'owner_name': 'Mirza Ghalib',
        'title_urdu': 'دیوانِ غالب',
        'title_hindi': 'दीवान-ए-ग़ालिब',
        'status': 'published',
        'total_pages': 2,
        'created_at': now,
        'updated_at': now,
      });
      remotePages.addAll([
        {
          'id': 'rp-1',
          'book_id': 'remote-book-1',
          'page_number': 1,
          'lines': [
            {'line_no': 1, 'urdu': 'دلِ ناداں', 'hindi': 'दिल-ए-नादाँ'}
          ],
          'updated_at': now,
        },
        {
          'id': 'rp-2',
          'book_id': 'remote-book-1',
          'page_number': 2,
          'lines': [
            {'line_no': 1, 'urdu': 'تجھے ہوا کیا ہے', 'hindi': 'तुझे हुआ क्या है'}
          ],
          'updated_at': now,
        },
      ]);
      remoteGlossary.add({
        'id': 'rg-1',
        'word': 'नादाँ',
        'search_key': 'नादाँ',
        'is_phrase': false,
        'related_words': ['नासमझ', 'भोला'],
        'updated_at': now,
      });

      final initialSummary = await sync.syncAll(syncMissingBookPages: true);
      expect(initialSummary.booksSynced, 1);
      expect(initialSummary.pagesSynced, 2);
      expect(initialSummary.glossarySynced, 1);

      // Remote published book synced with ownerName & pages
      final published = await db.watchPublishedBooks().first;
      expect(published.length, 1);
      expect(
        published.firstWhere((b) => b.id == 'remote-book-1').cachedPagesCount,
        2,
      );
      expect(
        published.firstWhere((b) => b.id == 'remote-book-1').ownerName,
        'Mirza Ghalib',
      );

      // Verify deterministic tie-breaker order=updated_at.asc.nullslast,id.asc.nullslast
      expect(
        recordedRequests.any(
          (r) => Uri.decodeFull(r)
              .contains('order=updated_at.asc.nullslast,id.asc.nullslast'),
        ),
        isTrue,
        reason: 'Requests were: $recordedRequests',
      );

      // Simulate remote page deletion: remove page 2 remotely & update total_pages
      remotePages.removeWhere((p) => p['page_number'] == 2);
      remoteBooks.first['total_pages'] = 1;
      final pruneChanges = await sync.syncBookPages('remote-book-1');
      // 1 inclusive >= checkpoint upsert (page 1) + 1 pruned row (page 2) = 2
      expect(pruneChanges, 2);
      expect(await db.getOrderedPageNumbers('remote-book-1'), [1]);

      // Authenticate creator session and test offline glossary fallback -> online push
      await client.auth.recoverSession(
        jsonEncode({
          'access_token': _fakeJwt('user-1'),
          'token_type': 'bearer',
          'expires_in': 7200,
          'refresh_token': 'refresh-token-1',
          'user': {
            'id': 'user-1',
            'aud': 'authenticated',
            'role': 'authenticated',
            'email': 'creator@example.com',
            'app_metadata': {'provider': 'google'},
            'user_metadata': {'full_name': 'Creator User'},
            'created_at': '2026-01-01T00:00:00.000Z',
          },
        }),
      );
      expect(client.auth.currentUser?.id, 'user-1');

      // Save word while cloud write temporarily fails -> saved offline (pendingSync: true)
      blockWritesTemporarily = true;
      final offlineSave = await sync.saveWordMeaningFromReader(
        word: 'ज़िद',
        relatedWords: ['हठ', 'अड़'],
      );
      expect(offlineSave.syncedToCloud, isFalse);
      expect(offlineSave.model.pendingSync, isTrue);

      // Recover connectivity & sync -> pending word uploads automatically via RPC
      blockWritesTemporarily = false;
      await sync.syncGlossary();
      expect(await db.getPendingGlossaryEntries(), isEmpty);
      expect(
        remoteGlossary.any((g) => g['search_key'] == 'जिद'),
        isTrue,
      );

      // Verify creator book creation populates ownerName + JSON import + publish pipeline
      final createdBook = await sync.createBook(
        titleHindi: 'नई किताब',
        titleUrdu: 'نئی کتاب',
      );
      expect(createdBook.ownerName, 'Creator User');
      final payload = JsonImportValidator.validateAndParse('''
      {
        "pages": [
          {
            "page_number": 1,
            "lines": [
              {"line_no": 1, "urdu": "سلام", "hindi": "सलाम"}
            ]
          }
        ],
        "glossary": [
          {"word": "सलाम", "related_words": ["नमस्कार"]}
        ]
      }
      ''');
      final importRes = await sync.importPagesAndGlossary(
        bookId: createdBook.id,
        payload: payload,
      );
      expect(importRes.pagesImported, 1);
      expect(importRes.glossaryMerged, 1);
      await sync.updateBookStatus(
        bookId: createdBook.id,
        status: BookStatus.published,
      );

      final lookup = await db.lookupWord3Level(currentToken: 'सलाम');
      expect(lookup.found, isTrue);
      expect(lookup.entry?.relatedWords, ['नमस्कार']);

      // Verify book metadata update (updateBookMetadata -> Supabase PATCH + SQLite)
      await sync.updateBookMetadata(
        bookId: createdBook.id,
        titleHindi: 'संशोधित किताब',
        titleUrdu: 'ترمیم شدہ کتاب',
      );
      final updatedLocal = await db.getBookById(createdBook.id);
      expect(updatedLocal?.titleHindi, 'संशोधित किताब');
      expect(updatedLocal?.titleUrdu, 'ترمیم شدہ کتاب');

      // Verify remote delete reconciliation removes deleted remote books while keeping owner's book
      remoteBooks.removeWhere((b) => b['id'] == 'remote-book-1');
      await sync.syncBooks();
      final afterRemoteDelete = await db.watchPublishedBooks().first;
      expect(afterRemoteDelete.any((b) => b.id == 'remote-book-1'), isFalse);
      expect(
        afterRemoteDelete.any((b) => b.id == createdBook.id),
        isTrue,
      );

      final progressEvents = <UploadProgress>[];
      final batchPages = [
        for (var p = 2; p <= 18; p++)
          {
            'page_number': p,
            'lines': [
              {'line_no': 1, 'urdu': 'سطر $p', 'hindi': 'पंक्ति $p'},
            ],
          },
      ];
      final batchPayload = JsonImportValidator.validateAndParse(
        jsonEncode({'pages': batchPages, 'glossary': const []}),
      );
      final batchRes = await sync.importPagesAndGlossary(
        bookId: createdBook.id,
        payload: batchPayload,
        onProgress: progressEvents.add,
      );
      expect(batchRes.pagesImported, 17);
      expect(progressEvents.length, greaterThanOrEqualTo(5));
      expect(
        progressEvents.any(
          (e) => e.stage == 'Uploading Pages' && e.detail.contains('Batch 2/2'),
        ),
        isTrue,
      );
      expect(progressEvents.last.fraction, 1.0);
      expect(progressEvents.last.stage, 'Upload Complete');
      for (var i = 1; i < progressEvents.length; i++) {
        expect(
          progressEvents[i].fraction,
          greaterThanOrEqualTo(progressEvents[i - 1].fraction),
        );
      }

      // Verify explicit owner book deletion (deleteBook -> Supabase DELETE + local SQLite + metadata cleanup)
      await sync.deleteBook(createdBook.id);
      expect(await db.getBookById(createdBook.id), isNull);
      expect(
        await db.getSyncMetadata('book_pages_sync_${createdBook.id}'),
        isNull,
      );
    });
  });
}
