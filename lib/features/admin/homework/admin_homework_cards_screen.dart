import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/theory_card.dart';
import '../../../models/theory_chapter.dart';
import '../../../repositories/homework_repository.dart';
import '../widgets/admin_ui.dart';
import 'admin_homework_quizzes_screen.dart';
import 'providers/homework_builder_provider.dart';
import 'widgets/homework_picker_scaffold.dart';

/// Question picker, step 2: the theory card.
class AdminHomeworkCardsScreen extends StatefulWidget {
  const AdminHomeworkCardsScreen({super.key, required this.chapter});

  final TheoryChapter chapter;

  @override
  State<AdminHomeworkCardsScreen> createState() =>
      _AdminHomeworkCardsScreenState();
}

class _AdminHomeworkCardsScreenState extends State<AdminHomeworkCardsScreen> {
  final HomeworkRepository _repository = HomeworkRepository();
  final TextEditingController _search = TextEditingController();

  List<TheoryCard>? _cards;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      final rows = await _repository.getTheoryCardsByChapter(widget.chapter.id);
      if (mounted) setState(() => _cards = rows);
    } catch (e) {
      debugPrint('Error loading homework theory cards: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final lang = Localizations.localeOf(context).languageCode;
    final builder = context.watch<HomeworkBuilderProvider>();
    final query = _search.text.trim().toLowerCase();
    final cards = _cards
        ?.where((c) =>
            (c.getLocalizedTitle(lang) ?? '').toLowerCase().contains(query) ||
            c.getLocalizedText(lang).toLowerCase().contains(query))
        .toList();

    return HomeworkPickerScaffold(
      title: widget.chapter.getLocalizedName(lang),
      body: _failed
          ? AdminMessage.loadFailed(context, _load)
          : cards == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: AdminSearchField(
                        controller: _search,
                        hint: l10n.hwPickSearchCard,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    Expanded(
                      child: ListView.separated(
                        itemCount: cards.length,
                        separatorBuilder: (_, _) => const Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                        ),
                        itemBuilder: (_, i) => _row(cards[i], builder, l10n),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _row(
    TheoryCard card,
    HomeworkBuilderProvider builder,
    AppLocalizations l10n,
  ) {
    final theme = Theme.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final title = (card.getLocalizedTitle(lang) ?? '').trim();
    final chosen = builder.selectedInSubtopic(card.subtopicId);
    final hasQuestions = card.subtopicId != null;
    return ListTile(
      enabled: hasQuestions,
      title: Text(
        title.isEmpty ? card.getLocalizedText(lang) : title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: !hasQuestions
          ? Text(l10n.hwPickNoQuestions)
          : chosen == 0
              ? null
              : Text(
                  l10n.hwPickViewChosen(chosen),
                  style: TextStyle(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () =>
          pushHomeworkPicker(context, AdminHomeworkQuizzesScreen(card: card)),
    );
  }
}
