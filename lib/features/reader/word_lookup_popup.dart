import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/data/models/word_meaning_model.dart';
import 'package:msm_books/features/auth/auth_providers.dart';

bool get isDesktopPlatform =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS);

Future<bool> showWordLookupPopup({
  required BuildContext context,
  required WordLookupResult initialResult,
  required ReaderColorPalette palette,
  String? suggestedPhrase,
}) async {
  if (isDesktopPlatform) {
    final updated = await showDialog<bool>(
      context: context,
      builder: (ctx) => Theme(
        data: AppTheme.forReader(palette),
        child: Dialog(
          backgroundColor: palette.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: palette.cardBorder),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: _WordLookupContent(
              initialResult: initialResult,
              palette: palette,
              suggestedPhrase: suggestedPhrase,
              isBottomSheet: false,
            ),
          ),
        ),
      ),
    );
    return updated ?? false;
  }

  final updated = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => Theme(
      data: AppTheme.forReader(palette),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: _WordLookupContent(
            initialResult: initialResult,
            palette: palette,
            suggestedPhrase: suggestedPhrase,
            isBottomSheet: true,
          ),
        ),
      ),
    ),
  );
  return updated ?? false;
}

class _WordLookupContent extends ConsumerStatefulWidget {
  const _WordLookupContent({
    required this.initialResult,
    required this.palette,
    required this.isBottomSheet,
    this.suggestedPhrase,
  });

  final WordLookupResult initialResult;
  final ReaderColorPalette palette;
  final bool isBottomSheet;
  final String? suggestedPhrase;

  @override
  ConsumerState<_WordLookupContent> createState() => _WordLookupContentState();
}

class _WordLookupContentState extends ConsumerState<_WordLookupContent> {
  late WordLookupResult _result;
  late TextEditingController _wordController;
  final TextEditingController _relatedController = TextEditingController();
  bool _showAddForm = false;
  bool _saving = false;
  String? _statusMessage;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _result = widget.initialResult;
    _showAddForm = !_result.found;
    _wordController = TextEditingController(
      text: _result.entry?.word ?? _result.queriedWord,
    );
  }

  @override
  void dispose() {
    _wordController.dispose();
    _relatedController.dispose();
    super.dispose();
  }

  Future<void> _copyWord(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() {
      _statusMessage = 'Copied "$text"';
    });
  }

  Future<void> _saveRelatedWords() async {
    final targetWord = _wordController.text.trim();
    final rawRelated = _relatedController.text;
    final words = rawRelated
        .split(RegExp(r'[,،\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    if (targetWord.isEmpty || words.isEmpty) {
      setState(() {
        _statusMessage =
            'Enter the Hindi word and at least 1 related word (comma separated).';
      });
      return;
    }

    setState(() {
      _saving = true;
      _statusMessage = null;
    });

    try {
      final saved = await ref
          .read(syncServiceProvider)
          .saveWordMeaningFromReader(
            word: targetWord,
            relatedWords: words,
          );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _changed = true;
        _showAddForm = false;
        _relatedController.clear();
        _result = WordLookupResult(
          queriedWord: _result.queriedWord,
          entry: saved.model,
          matchLevel: saved.model.isPhrase
              ? WordMatchLevel.phraseExact
              : WordMatchLevel.wordExact,
        );
        _statusMessage = saved.syncedToCloud
            ? 'Saved offline & synced to Supabase.'
            : 'Saved offline on this device.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _statusMessage = 'Could not save word: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final theme = Theme.of(context);
    final entry = _result.entry;
    final displayTitle = entry?.word ?? _result.queriedWord;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          Navigator.of(context).pop(_changed);
        }
      },
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.isBottomSheet)
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: palette.cardBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayTitle,
                        style: TextStyle(
                          fontFamily: AppConstants.hindiFontFamily,
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: palette.urduInk,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _BadgePill(
                            label: _result.found
                                ? _result.matchLevel!.label
                                : 'Not in Glossary',
                            background: _result.found
                                ? palette.accent.withValues(alpha: 0.14)
                                : palette.cardBorder.withValues(alpha: 0.5),
                            foreground: _result.found
                                ? palette.accent
                                : palette.mutedInk,
                          ),
                          if (entry != null && entry.isPhrase)
                            _BadgePill(
                              label: 'Phrase',
                              background:
                                  palette.accent.withValues(alpha: 0.12),
                              foreground: palette.accent,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Copy Word',
                  onPressed: () => _copyWord(displayTitle),
                  icon: Icon(Icons.copy_rounded, color: palette.accent),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(_changed),
                  icon: Icon(Icons.close_rounded, color: palette.mutedInk),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(color: palette.cardBorder, height: 1),
            const SizedBox(height: 16),
            if (entry != null) ...[
              Text(
                'आसान हिंदी मायने / Related Words',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: palette.mutedInk,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: entry.relatedWords.map((meaning) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: palette.accent.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: palette.accent.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      meaning,
                      style: TextStyle(
                        fontFamily: AppConstants.hindiFontFamily,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: palette.urduInk,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _copyWord(displayTitle),
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copy Word'),
                  ),
                  TextButton.icon(
                    onPressed: () =>
                        setState(() => _showAddForm = !_showAddForm),
                    icon: Icon(
                      _showAddForm ? Icons.expand_less : Icons.add_rounded,
                      size: 18,
                    ),
                    label: Text(
                      _showAddForm ? 'Hide Form' : 'Add Related Words',
                    ),
                  ),
                ],
              ),
            ] else ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: palette.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'इस शब्द का अर्थ अभी ऑफ़लाइन शब्दकोश में नहीं मिला।',
                      style: TextStyle(
                        fontFamily: AppConstants.hindiFontFamily,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: palette.urduInk,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Copy this word or add 2–4 simple Hindi related words below so it opens offline next time.',
                      style: TextStyle(
                        fontSize: 13,
                        color: palette.mutedInk,
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => _copyWord(_result.queriedWord),
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('Copy Word'),
                    ),
                  ],
                ),
              ),
            ],
            if (_showAddForm) ...[
              const SizedBox(height: 16),
              Text(
                entry == null ? 'Add Related Words' : 'Add More Related Words',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: palette.urduInk,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              if (widget.suggestedPhrase != null &&
                  widget.suggestedPhrase != _wordController.text.trim())
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ActionChip(
                    label: Text('Use phrase: ${widget.suggestedPhrase}'),
                    onPressed: () {
                      _wordController.text = widget.suggestedPhrase!;
                    },
                  ),
                ),
              TextField(
                controller: _wordController,
                style: TextStyle(
                  fontFamily: AppConstants.hindiFontFamily,
                  color: palette.urduInk,
                ),
                decoration: const InputDecoration(
                  labelText: 'Hindi Word / Phrase',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _relatedController,
                style: TextStyle(
                  fontFamily: AppConstants.hindiFontFamily,
                  color: palette.urduInk,
                ),
                decoration: const InputDecoration(
                  labelText: 'Related Hindi Words (comma separated)',
                  hintText: 'उदा: शांत, चुपचाप, सन्नाटा',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _saveRelatedWords,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_rounded, size: 18),
                  label: Text(_saving ? 'Saving...' : 'Save to Glossary'),
                ),
              ),
            ],
            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _statusMessage!,
                style: TextStyle(
                  fontSize: 13,
                  color: palette.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}
