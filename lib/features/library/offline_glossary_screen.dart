import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/core/widgets/app_error_page.dart';
import 'package:msm_books/core/widgets/glass_card.dart';
import 'package:msm_books/features/auth/auth_providers.dart';
import 'package:msm_books/features/library/library_providers.dart';

class OfflineGlossaryScreen extends ConsumerStatefulWidget {
  const OfflineGlossaryScreen({super.key});

  @override
  ConsumerState<OfflineGlossaryScreen> createState() =>
      _OfflineGlossaryScreenState();
}

class _OfflineGlossaryScreenState extends ConsumerState<OfflineGlossaryScreen> {
  String _query = '';

  Future<void> _showAddWordDialog() async {
    final wordController = TextEditingController();
    final relatedController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      builder: (ctx) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
        contentPadding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
        actionsPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
        title: const Text('Add Offline Word'),
        content: SizedBox(
          width: 420,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: wordController,
                  autofocus: true,
                  style: const TextStyle(
                    fontFamily: AppConstants.hindiFontFamily,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Hindi Word / Phrase *',
                    hintText: 'उदा: ख़ामोश',
                  ),
                  validator: (val) => (val == null || val.trim().isEmpty)
                      ? 'Word is required'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: relatedController,
                  style: const TextStyle(
                    fontFamily: AppConstants.hindiFontFamily,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Related Hindi Words (comma separated) *',
                    hintText: 'उदा: शांत, चुपचाप, सन्नाटा',
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Enter at least 1 related word';
                    }
                    final parts = val
                        .split(RegExp(r'[,،\n]+'))
                        .map((e) => e.trim())
                        .where((e) => e.isNotEmpty)
                        .toList();
                    return parts.isEmpty
                        ? 'Enter at least 1 related word'
                        : null;
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    final word = wordController.text.trim();
    final related = relatedController.text
        .split(RegExp(r'[,،\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    wordController.dispose();
    relatedController.dispose();

    if (confirmed != true || !mounted) return;
    final result = await ref.read(syncServiceProvider).saveWordMeaningFromReader(
          word: word,
          relatedWords: related,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.syncedToCloud
              ? 'Saved "${result.model.word}" offline & synced.'
              : 'Saved "${result.model.word}" offline on this device.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final resultsAsync = ref.watch(glossarySearchProvider(_query));
    final totalCount = ref.watch(glossaryCountProvider).valueOrNull ?? 0;
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddWordDialog,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Word'),
      ),
      body: PremiumBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: GlassCard(
                      borderRadius: 18,
                      blurSigma: 20,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [palette.spineStart, palette.spineEnd],
                              ),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color:
                                    palette.goldAccent.withValues(alpha: 0.50),
                              ),
                            ),
                            child: Icon(
                              Icons.auto_stories_rounded,
                              size: 20,
                              color: palette.goldAccent,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Offline Hindi Glossary',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  '$totalCount offline words • 0ms lookup',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: palette.mutedInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: InputDecoration(
                        hintText:
                            'Search word (nukta optional, e.g. खामोश)...',
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: palette.goldAccent,
                        ),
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
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child: resultsAsync.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (e, _) => AppErrorView(
                        error: e,
                        onRetry: () =>
                            ref.invalidate(glossarySearchProvider(_query)),
                      ),
                      data: (items) {
                        if (items.isEmpty) {
                          return Center(
                            child: GlassCard(
                              margin: const EdgeInsets.all(24),
                              padding: const EdgeInsets.all(28),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.auto_stories_outlined,
                                    size: 46,
                                    color: palette.goldAccent,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _query.trim().isEmpty
                                        ? 'No offline glossary words yet'
                                        : 'No matching glossary entries',
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Import JSON pages, sync published books, or add words manually.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: palette.mutedInk,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (ctx, i) {
                            final item = items[i];
                            return GlassCard(
                              borderRadius: 18,
                              blurSigma: 16,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                item.word,
                                                style: TextStyle(
                                                  fontFamily: AppConstants
                                                      .hindiFontFamily,
                                                  fontSize: 17,
                                                  fontWeight: FontWeight.w700,
                                                  color: palette.goldAccent,
                                                ),
                                              ),
                                            ),
                                            if (item.isPhrase) ...[
                                              const SizedBox(width: 8),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: palette.successBg,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                    999,
                                                  ),
                                                ),
                                                child: Text(
                                                  'Phrase',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: palette.successFg,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: item.relatedWords
                                              .map(
                                                (rw) => Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 10,
                                                    vertical: 4,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white
                                                        .withValues(
                                                      alpha: 0.06,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      10,
                                                    ),
                                                    border: Border.all(
                                                      color: Colors.white
                                                          .withValues(
                                                        alpha: 0.10,
                                                      ),
                                                    ),
                                                  ),
                                                  child: Text(
                                                    rw,
                                                    style: const TextStyle(
                                                      fontFamily: AppConstants
                                                          .hindiFontFamily,
                                                      fontSize: 13.5,
                                                    ),
                                                  ),
                                                ),
                                              )
                                              .toList(),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
