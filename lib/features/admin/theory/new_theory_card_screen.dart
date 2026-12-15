import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../l10n/app_localizations.dart';
import '../../../services/translation_service.dart';
import '../services/admin_repository.dart';

/// What [NewTheoryCardScreen] returns after a card is created.
typedef CreatedTheoryCard = ({int cardId, int subtopicId, String title});

/// Creates a theory card at the end of a chapter. The admin writes Italian;
/// English and Bangla are auto-translated and stay editable. Pictures and
/// audio are added afterwards in the full card editor.
class NewTheoryCardScreen extends StatefulWidget {
  const NewTheoryCardScreen({
    super.key,
    required this.chapterId,
    required this.chapterName,
  });

  final int chapterId;
  final String chapterName;

  @override
  State<NewTheoryCardScreen> createState() => _NewTheoryCardScreenState();
}

class _NewTheoryCardScreenState extends State<NewTheoryCardScreen> {
  final AdminRepository _repository = AdminRepository();
  final _formKey = GlobalKey<FormState>();

  final _titleIt = TextEditingController();
  final _titleEn = TextEditingController();
  final _titleBn = TextEditingController();
  final _textIt = TextEditingController();
  final _textEn = TextEditingController();
  final _textBn = TextEditingController();

  late final AutoTranslateGroup _trTitle = AutoTranslateGroup(
    italian: _titleIt,
    english: _titleEn,
    bangla: _titleBn,
  );
  late final AutoTranslateGroup _trText = AutoTranslateGroup(
    italian: _textIt,
    english: _textEn,
    bangla: _textBn,
  );

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // Touch the groups so they start listening straight away.
    _trTitle;
    _trText;
  }

  @override
  void dispose() {
    _trTitle.dispose();
    _trText.dispose();
    for (final c in [_titleIt, _titleEn, _titleBn, _textIt, _textEn, _textBn]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _orNull(TextEditingController c) {
    final value = c.text.trim();
    return value.isEmpty ? null : value;
  }

  Future<void> _create() async {
    final l10n = AppLocalizations.of(context)!;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    await Future.wait([_trTitle.settle(), _trText.settle()]);
    if (!mounted) return;

    try {
      final created = await _repository.createTheoryCard(
        chapterId: widget.chapterId,
        titleIt: _titleIt.text.trim(),
        titleEn: _orNull(_titleEn),
        titleBn: _orNull(_titleBn),
        textIt: _textIt.text.trim(),
        textEn: _orNull(_textEn),
        textBn: _orNull(_textBn),
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.pop<CreatedTheoryCard>(context, (
        cardId: created.cardId,
        subtopicId: created.subtopicId,
        title: _titleIt.text.trim(),
      ));
    } catch (e) {
      debugPrint('Error creating theory card: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.adminCreateCardFailed),
          backgroundColor: Theme.of(context).colorScheme.error,
          duration: const Duration(seconds: 6),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.adminAddTheoryCard),
            Text(
              widget.chapterName,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Card(
              margin: EdgeInsets.zero,
              color: theme.colorScheme.secondaryContainer.withValues(
                alpha: 0.5,
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline,
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.adminNewCardIntro,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _section(l10n.adminTitleSection),
            TextFormField(
              controller: _titleIt,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: '${l10n.adminTitleIt} *',
                border: const OutlineInputBorder(),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? l10n.adminTitleRequired
                  : null,
            ),
            const AutoTranslateSourceHint(),
            const SizedBox(height: 12),
            TextFormField(
              controller: _titleEn,
              decoration: InputDecoration(
                labelText: l10n.adminTitleEn,
                border: const OutlineInputBorder(),
              ),
            ),
            AutoTranslateHint(group: _trTitle, lang: 'en'),
            const SizedBox(height: 12),
            TextFormField(
              controller: _titleBn,
              decoration: InputDecoration(
                labelText: l10n.adminTitleBn,
                border: const OutlineInputBorder(),
              ),
            ),
            AutoTranslateHint(group: _trTitle, lang: 'bn'),
            _section(l10n.adminContentSection),
            TextFormField(
              controller: _textIt,
              minLines: 5,
              maxLines: 12,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: '${l10n.adminTextIt} *',
                hintText: l10n.adminEnterTextIt,
                alignLabelWithHint: true,
                border: const OutlineInputBorder(),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? l10n.adminFieldRequired
                  : null,
            ),
            const AutoTranslateSourceHint(),
            const SizedBox(height: 12),
            TextFormField(
              controller: _textEn,
              minLines: 4,
              maxLines: 12,
              decoration: InputDecoration(
                labelText: l10n.adminTextEn,
                alignLabelWithHint: true,
                border: const OutlineInputBorder(),
              ),
            ),
            AutoTranslateHint(group: _trText, lang: 'en'),
            const SizedBox(height: 12),
            TextFormField(
              controller: _textBn,
              minLines: 4,
              maxLines: 12,
              decoration: InputDecoration(
                labelText: l10n.adminTextBn,
                alignLabelWithHint: true,
                border: const OutlineInputBorder(),
              ),
            ),
            AutoTranslateHint(group: _trText, lang: 'bn'),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _saving ? null : _create,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            icon: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check),
            label: Text(l10n.adminCreateCard),
          ),
        ),
      ),
    );
  }

  Widget _section(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
