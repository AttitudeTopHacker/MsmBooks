import 'package:flutter/material.dart';
import 'package:msm_books/core/constants/app_constants.dart';
import 'package:msm_books/core/theme/app_theme.dart';
import 'package:msm_books/data/models/book_model.dart';

/// Shared spacious dark dialog for creating a new book or updating its Hindi/Urdu titles.
Future<({String titleHindi, String titleUrdu})?> showBookTitleDialog(
  BuildContext context, {
  BookModel? existing,
}) async {
  final hindiController =
      TextEditingController(text: existing?.titleHindi ?? '');
  final urduController = TextEditingController(text: existing?.titleUrdu ?? '');
  final formKey = GlobalKey<FormState>();
  final palette = AppPalette.of(context);

  final confirmed = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.72),
    builder: (ctx) => AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
      contentPadding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [palette.spineStart, palette.spineEnd],
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: palette.goldAccent.withValues(alpha: 0.50),
              ),
            ),
            child: Icon(
              existing == null ? Icons.menu_book_rounded : Icons.edit_rounded,
              size: 18,
              color: palette.goldAccent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              existing == null ? 'Create New Book' : 'Update Book Title',
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: hindiController,
                autofocus: true,
                style: const TextStyle(
                  fontFamily: AppConstants.hindiFontFamily,
                ),
                decoration: const InputDecoration(
                  labelText: 'Hindi / Display Title *',
                  hintText: 'उदा: दीवान-ए-ग़ालिब',
                ),
                validator: (val) => (val == null || val.trim().isEmpty)
                    ? 'Hindi title is required'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: urduController,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontFamily: AppConstants.urduFontFamily,
                  height: 1.8,
                ),
                decoration: const InputDecoration(
                  labelText: 'Urdu Title (Optional)',
                  hintText: 'دیوانِ غالب',
                ),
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
          child: Text(existing == null ? 'Create Draft' : 'Save'),
        ),
      ],
    ),
  );

  final titleHindi = hindiController.text.trim();
  final titleUrdu = urduController.text.trim();
  hindiController.dispose();
  urduController.dispose();

  if (confirmed != true) return null;
  return (titleHindi: titleHindi, titleUrdu: titleUrdu);
}
