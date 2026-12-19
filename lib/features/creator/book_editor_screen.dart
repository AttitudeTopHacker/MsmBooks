import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/core/utils/gemini_prompt_builder.dart';
import 'package:msm_books/core/widgets/app_error_page.dart';
import 'package:msm_books/core/widgets/glass_card.dart';
import 'package:msm_books/core/utils/json_import_validator.dart';
import 'package:msm_books/core/widgets/shimmer.dart';
import 'package:msm_books/data/local/app_database.dart';
import 'package:msm_books/data/models/book_model.dart';
import 'package:msm_books/data/remote/supabase_sync_service.dart';
import 'package:msm_books/features/auth/auth_providers.dart';
import 'package:msm_books/features/creator/book_title_dialog.dart';
import 'package:msm_books/features/creator/creator_providers.dart';
import 'package:msm_books/features/reader/reader_providers.dart';
import 'package:msm_books/features/reader/reader_screen.dart';

class BookEditorScreen extends ConsumerStatefulWidget {
  const BookEditorScreen({
    super.key,
    required this.bookId,
  });

  final String bookId;

  @override
  ConsumerState<BookEditorScreen> createState() => _BookEditorScreenState();
}

class _BookEditorScreenState extends ConsumerState<BookEditorScreen> {
  final TextEditingController _jsonController = TextEditingController();
  final TextEditingController _startPageController = TextEditingController();
  bool _startPageEditedByUser = false;

  ValidatedImportPayload? _validatedPayload;
  List<String> _validationErrors = const [];
  bool _importing = false;
  UploadProgress? _uploadProgress;
  bool _syncingPages = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_syncExistingPages);
  }

  @override
  void dispose() {
    _jsonController.dispose();
    _startPageController.dispose();
    super.dispose();
  }

  Future<void> _syncExistingPages() async {
    final sync = ref.read(syncServiceProvider);
    if (!sync.isCloudEnabled) return;
    if (mounted) setState(() => _syncingPages = true);
    try {
      final pagesChanged = await sync.syncBookPages(widget.bookId);
      if (mounted && pagesChanged > 0) {
        ref.invalidate(maxPageNumberProvider(widget.bookId));
        ref.invalidate(orderedPageNumbersProvider(widget.bookId));
        ref.invalidate(pageContentProvider);
      }
    } catch (_) {
      // Keep local view functional offline.
    } finally {
      if (mounted) setState(() => _syncingPages = false);
    }
  }

  int _resolveStartPage(int maxPage) {
    if (_startPageEditedByUser) {
      final parsed = int.tryParse(_startPageController.text.trim());
      if (parsed != null && parsed >= 1) return parsed;
    }
    return maxPage + 1;
  }

  Future<void> _copyGeminiPrompt(int startPage) async {
    final prompt = GeminiPromptBuilder.buildPrompt(startPage: startPage);
    await Clipboard.setData(ClipboardData(text: prompt));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Copied Gemini 2-step prompt starting at Page $startPage!',
        ),
      ),
    );
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text;
    if (text == null || text.trim().isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Clipboard does not contain text.')),
      );
      return;
    }
    _jsonController.text = text;
    _validateJson();
  }

  void _validateJson() {
    try {
      final parsed = JsonImportValidator.validateAndParse(_jsonController.text);
      setState(() {
        _validatedPayload = parsed;
        _validationErrors = const [];
      });
    } on JsonImportValidationException catch (e) {
      setState(() {
        _validatedPayload = null;
        _validationErrors = e.errors;
      });
    }
  }

  Future<void> _importValidatedJson() async {
    _validateJson();
    final payload = _validatedPayload;
    if (payload == null) return;

    setState(() {
      _importing = true;
      _uploadProgress = UploadProgress(
        fraction: 0.04,
        stage: 'Starting Upload...',
        detail:
            '${payload.pages.length} pages • ${payload.glossary.length} words',
      );
    });
    try {
      final result = await ref.read(syncServiceProvider).importPagesAndGlossary(
            bookId: widget.bookId,
            payload: payload,
            onProgress: (progress) {
              if (mounted) setState(() => _uploadProgress = progress);
            },
          );

      ref.invalidate(maxPageNumberProvider(widget.bookId));
      ref.invalidate(orderedPageNumbersProvider(widget.bookId));
      ref.invalidate(pageContentProvider);

      if (!mounted) return;
      setState(() {
        _importing = false;
        _uploadProgress = null;
        _jsonController.clear();
        _validatedPayload = null;
        _validationErrors = const [];
        _startPageEditedByUser = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported ${result.pagesImported} pages & merged ${result.glossaryMerged} glossary words!',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _uploadProgress = null;
      });
      await presentOperationError(
        context,
        e,
        onRetry: _importValidatedJson,
      );
    }
  }

  Future<void> _togglePublish(BookModel book) async {
    final target = book.isPublished ? BookStatus.draft : BookStatus.published;
    setState(() {
      _uploadProgress = UploadProgress(
        fraction: 0.5,
        stage: target == BookStatus.published
            ? 'Publishing Book...'
            : 'Moving to Drafts...',
        detail: 'Updating status on Supabase',
      );
    });
    try {
      await ref.read(syncServiceProvider).updateBookStatus(
            bookId: book.id,
            status: target,
          );
      if (!mounted) return;
      setState(() => _uploadProgress = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            target == BookStatus.published
                ? '"${book.titleHindi}" published!'
                : '"${book.titleHindi}" moved to Drafts.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadProgress = null);
      await presentOperationError(
        context,
        e,
        onRetry: () => _togglePublish(book),
      );
    }
  }

  Future<void> _editBookTitle(BookModel book) async {
    final result = await showBookTitleDialog(context, existing: book);
    if (result == null || !mounted) return;

    setState(() {
      _uploadProgress = const UploadProgress(
        fraction: 0.5,
        stage: 'Updating Book Title...',
        detail: 'Syncing metadata to Supabase',
      );
    });
    try {
      await ref.read(syncServiceProvider).updateBookMetadata(
            bookId: book.id,
            titleHindi: result.titleHindi,
            titleUrdu: result.titleUrdu,
          );
      if (!mounted) return;
      setState(() => _uploadProgress = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Updated "${result.titleHindi}".')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadProgress = null);
      await presentOperationError(context, e);
    }
  }

  Future<void> _confirmDeleteBook(BookModel book) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.72),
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

    setState(() {
      _uploadProgress = const UploadProgress(
        fraction: 0.55,
        stage: 'Deleting Book...',
        detail: 'Removing book & pages from Supabase',
      );
    });
    try {
      await ref.read(syncServiceProvider).deleteBook(book.id);
      if (!mounted) return;
      setState(() => _uploadProgress = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Deleted "${book.titleHindi}".')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadProgress = null);
      await presentOperationError(context, e);
    }
  }

  Future<void> _loadPageForEdit(PageSummary summary) async {
    final page = await ref
        .read(appDatabaseProvider)
        .getPageByNumber(widget.bookId, summary.pageNumber);
    if (page == null || !mounted) return;
    final formatted = const JsonEncoder.withIndent('  ').convert({
      'pages': [
        {
          'page_number': page.pageNumber,
          'lines': page.lines.map((l) => l.toJson()).toList(),
        },
      ],
      'glossary': <Object>[],
    });
    _jsonController.text = formatted;
    _validateJson();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Loaded Page ${page.pageNumber} JSON — edit lines & tap Import to update.',
        ),
      ),
    );
  }

  Future<void> _deletePage(PageSummary page) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete Page ${page.pageNumber}?'),
        content: const Text(
          'This removes the page from Supabase and local storage.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(syncServiceProvider).deletePage(
            bookId: widget.bookId,
            pageId: page.id,
          );
      ref.invalidate(maxPageNumberProvider(widget.bookId));
      ref.invalidate(orderedPageNumbersProvider(widget.bookId));
    } catch (e) {
      if (!mounted) return;
      await presentOperationError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(bookDetailProvider(widget.bookId)).valueOrNull;
    final summariesAsync = ref.watch(bookPageSummariesProvider(widget.bookId));
    final maxPageAsync = ref.watch(maxPageNumberProvider(widget.bookId));
    final maxPage = maxPageAsync.valueOrNull ?? (book?.totalPages ?? 0);

    if (!_startPageEditedByUser) {
      final expectedText = '${maxPage + 1}';
      if (_startPageController.text != expectedText) {
        _startPageController.text = expectedText;
      }
    }

    final existingPageNumbers = {
      for (final s in summariesAsync.valueOrNull ?? const <PageSummary>[])
        s.pageNumber,
    };

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              book?.titleHindi ?? 'Book Editor',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: AppConstants.hindiFontFamily,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '${book?.totalPages ?? existingPageNumbers.length} Pages • ${book?.isPublished == true ? 'Published' : 'Draft'}',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
        actions: [
          if (_syncingPages)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              tooltip: 'Sync Pages',
              onPressed: _syncExistingPages,
              icon: const Icon(Icons.sync_rounded),
            ),
          if (book != null)
            TextButton.icon(
              onPressed: () => _togglePublish(book),
              icon: Icon(
                book.isPublished
                    ? Icons.visibility_off_outlined
                    : Icons.publish_rounded,
                size: 18,
              ),
              label: Text(book.isPublished ? 'Unpublish' : 'Publish Book'),
            ),
          IconButton(
            tooltip: 'Open Reader',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReaderScreen(bookId: widget.bookId),
                ),
              );
            },
            icon: const Icon(Icons.chrome_reader_mode_outlined),
          ),
          if (book != null)
            PopupMenuButton<String>(
              tooltip: 'Book actions',
              offset: const Offset(0, 6),
              onSelected: (value) {
                if (value == 'rename') _editBookTitle(book);
                if (value == 'delete') _confirmDeleteBook(book);
              },
              itemBuilder: (ctx) {
                final palette = AppPalette.of(ctx);
                return [
                  buildStyledPopupItem(
                    value: 'rename',
                    icon: Icons.edit_outlined,
                    label: 'Update Book Title',
                    accentColor: palette.goldAccent,
                  ),
                  const PopupMenuDivider(height: 8),
                  buildStyledPopupItem(
                    value: 'delete',
                    icon: Icons.delete_outline_rounded,
                    label: 'Delete Book',
                    accentColor: Theme.of(ctx).colorScheme.error,
                    isDestructive: true,
                  ),
                ];
              },
            ),
        ],
      ),
      body: PremiumBackdrop(
        child: Column(
          children: [
            if (_uploadProgress != null)
              UploadProgressCard(
                stage: _uploadProgress!.stage,
                detail: _uploadProgress!.detail,
                fraction: _uploadProgress!.fraction,
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              )
            else if (_syncingPages)
              const UploadProgressCard(
                stage: 'Syncing Book Pages...',
                detail: 'Checking Supabase for updates',
                margin: EdgeInsets.fromLTRB(16, 12, 16, 4),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (ctx, constraints) {
                  final isWide = constraints.maxWidth >= 920;
                  final importPane = _ImportWorkflowPane(
                    maxPage: maxPage,
                    startPageController: _startPageController,
                    onStartPageChanged: () => _startPageEditedByUser = true,
                    onCopyPrompt: () =>
                        _copyGeminiPrompt(_resolveStartPage(maxPage)),
                    jsonController: _jsonController,
                    onPasteJson: _pasteFromClipboard,
                    onLoadSampleJson: () {
                      _jsonController.text =
                          JsonImportValidator.sampleImportJson;
                      _validateJson();
                    },
                    onClearJson: () {
                      _jsonController.clear();
                      setState(() {
                        _validatedPayload = null;
                        _validationErrors = const [];
                      });
                    },
                    onValidate: _validateJson,
                    onImport: _importValidatedJson,
                    validatedPayload: _validatedPayload,
                    validationErrors: _validationErrors,
                    existingPageNumbers: existingPageNumbers,
                    importing: _importing,
                    uploadProgress: _uploadProgress,
                  );

                  final pagesPane = _ExistingPagesPane(
                    summariesAsync: summariesAsync,
                    onOpenPage: (pageNo) {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ReaderScreen(
                            bookId: widget.bookId,
                            initialPageNumber: pageNo,
                          ),
                        ),
                      );
                    },
                    onEditPage: _loadPageForEdit,
                    onDeletePage: _deletePage,
                  );

                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 6,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(18),
                            child: importPane,
                          ),
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(
                          flex: 4,
                          child: pagesPane,
                        ),
                      ],
                    );
                  }

                  return DefaultTabController(
                    length: 2,
                    child: Column(
                      children: [
                        TabBar(
                          tabs: [
                            const Tab(text: 'Add Pages (JSON)'),
                            Tab(text: 'Pages (${existingPageNumbers.length})'),
                          ],
                        ),
                        Expanded(
                          child: TabBarView(
                            children: [
                              SingleChildScrollView(
                                padding: const EdgeInsets.all(16),
                                child: importPane,
                              ),
                              pagesPane,
                            ],
                          ),
                        ),
                      ],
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

class _ImportWorkflowPane extends StatelessWidget {
  const _ImportWorkflowPane({
    required this.maxPage,
    required this.startPageController,
    required this.onStartPageChanged,
    required this.onCopyPrompt,
    required this.jsonController,
    required this.onPasteJson,
    required this.onLoadSampleJson,
    required this.onClearJson,
    required this.onValidate,
    required this.onImport,
    required this.validatedPayload,
    required this.validationErrors,
    required this.existingPageNumbers,
    required this.importing,
    this.uploadProgress,
  });

  final int maxPage;
  final TextEditingController startPageController;
  final VoidCallback onStartPageChanged;
  final VoidCallback onCopyPrompt;
  final TextEditingController jsonController;
  final VoidCallback onPasteJson;
  final VoidCallback onLoadSampleJson;
  final VoidCallback onClearJson;
  final VoidCallback onValidate;
  final VoidCallback onImport;
  final ValidatedImportPayload? validatedPayload;
  final List<String> validationErrors;
  final Set<int> existingPageNumbers;
  final bool importing;
  final UploadProgress? uploadProgress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome_rounded,
                      color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '1. Copy Universal Gemini Prompt',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Last synced page: $maxPage. Prompt omits book_title so imported pages attach directly to this book\'s ID, and instructs Gemini to run the 2-step clarity check before outputting JSON.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  SizedBox(
                    width: 130,
                    child: TextField(
                      controller: startPageController,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => onStartPageChanged(),
                      decoration: const InputDecoration(
                        labelText: 'Start Page #',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: FilledButton.icon(
                        onPressed: onCopyPrompt,
                        icon: const Icon(Icons.copy_all_rounded, size: 18),
                        label: const Text('Copy Gemini Prompt'),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
                Text(
                  '2. Paste & Validate Gemini JSON',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: onPasteJson,
                      icon: const Icon(Icons.content_paste_rounded, size: 16),
                      label: const Text('Paste'),
                    ),
                    OutlinedButton.icon(
                      onPressed: onLoadSampleJson,
                      icon: const Icon(Icons.data_object_rounded, size: 16),
                      label: const Text('Load Sample JSON'),
                    ),
                    if (jsonController.text.isNotEmpty)
                      TextButton(
                        onPressed: onClearJson,
                        child: const Text('Clear'),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: jsonController,
                  minLines: 8,
                  maxLines: 14,
                  onChanged: (_) {
                    if (validatedPayload != null ||
                        validationErrors.isNotEmpty) {
                      onValidate();
                    }
                  },
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12.5,
                  ),
                  decoration: const InputDecoration(
                    hintText: '{ "pages": [...], "glossary": [...] }',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: importing ? null : onValidate,
                      icon: const Icon(Icons.verified_outlined, size: 18),
                      label: const Text('Validate JSON'),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: importing ? null : onImport,
                        icon: importing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.cloud_upload_rounded, size: 18),
                        label: Text(
                          importing
                              ? 'Uploading ${((uploadProgress?.fraction ?? 0) * 100).round()}%...'
                              : 'Import Pages & Merge Glossary',
                        ),
                      ),
                    ),
                  ],
                ),
                if (validationErrors.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Validation Errors',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.onErrorContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final err in validationErrors.take(8))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              '• $err',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (validatedPayload != null) ...[
                  const SizedBox(height: 14),
                  _ValidatedPreviewCard(
                    payload: validatedPayload!,
                    existingPageNumbers: existingPageNumbers,
                  ),
                ],
              ],
          ),
        ),
      ],
    );
  }
}

class _ValidatedPreviewCard extends StatelessWidget {
  const _ValidatedPreviewCard({
    required this.payload,
    required this.existingPageNumbers,
  });

  final ValidatedImportPayload payload;
  final Set<int> existingPageNumbers;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final updateCount = payload.pages
        .where((p) => existingPageNumbers.contains(p.pageNumber))
        .length;
    final newCount = payload.pages.length - updateCount;
    final pageList = payload.pages.map((p) => p.pageNumber).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.successBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: palette.emeraldAccent.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.check_circle_rounded,
                  color: palette.successFg, size: 18),
              const SizedBox(width: 8),
              Text(
                'Valid JSON Ready to Import',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: palette.successFg,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Pages (${pageList.join(", ")}): $newCount new, $updateCount updates • ${payload.totalLines} lines total',
            style: TextStyle(fontSize: 13, color: palette.successFg),
          ),
          const SizedBox(height: 4),
          Text(
            'Glossary: ${payload.glossary.length} normalized entries ready for UPSERT + Set merge',
            style: TextStyle(fontSize: 13, color: palette.successFg),
          ),
        ],
      ),
    );
  }
}

class _ExistingPagesPane extends StatelessWidget {
  const _ExistingPagesPane({
    required this.summariesAsync,
    required this.onOpenPage,
    required this.onEditPage,
    required this.onDeletePage,
  });

  final AsyncValue<List<PageSummary>> summariesAsync;
  final void Function(int pageNumber) onOpenPage;
  final void Function(PageSummary summary) onEditPage;
  final void Function(PageSummary summary) onDeletePage;

  @override
  Widget build(BuildContext context) {
    return summariesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => AppErrorView(error: err),
      data: (summaries) {
        if (summaries.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No pages added to this book yet.\nUse "Copy Gemini Prompt" and paste JSON to import your first batch.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(14),
          itemCount: summaries.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (ctx, index) {
            final item = summaries[index];
            return GlassCard(
              borderRadius: 16,
              blurSigma: 12,
              child: ListTile(
                onTap: () => onOpenPage(item.pageNumber),
                leading: CircleAvatar(
                  child: Text(
                    '${item.pageNumber}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                title: Text(
                  item.previewHindi.isNotEmpty
                      ? item.previewHindi
                      : 'Page ${item.pageNumber}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppConstants.hindiFontFamily,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Page ${item.pageNumber} • ${item.lineCount} lines',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Load JSON to Edit Page',
                      onPressed: () => onEditPage(item),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: 'Delete Page',
                      onPressed: () => onDeletePage(item),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
