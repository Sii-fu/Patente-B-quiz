import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/question.dart';
import '../../../models/theory_card.dart';
import '../../../repositories/homework_repository.dart';
import '../widgets/admin_ui.dart';
import 'providers/homework_builder_provider.dart';
import 'widgets/homework_picker_scaffold.dart';
import 'widgets/homework_question_tile.dart';

/// Question picker, step 3: tick the questions of one theory card.
class AdminHomeworkQuizzesScreen extends StatefulWidget {
  const AdminHomeworkQuizzesScreen({super.key, required this.card});

  final TheoryCard card;

  @override
  State<AdminHomeworkQuizzesScreen> createState() =>
      _AdminHomeworkQuizzesScreenState();
}

class _AdminHomeworkQuizzesScreenState
    extends State<AdminHomeworkQuizzesScreen> {
  static const _pageSize = 200;

  final HomeworkRepository _repository = HomeworkRepository();
  final TextEditingController _search = TextEditingController();

  /// Every question of the card. Null while loading.
  List<Question>? _questions;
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
      final all = <Question>[];
      while (true) {
        final page = await _repository.getQuestionsBySubtopicPaged(
          subtopicId: widget.card.subtopicId!,
          limit: _pageSize,
          offset: all.length,
        );
        all.addAll(page);
        if (page.length < _pageSize) break;
      }
      if (mounted) setState(() => _questions = all);
    } catch (e) {
      debugPrint('Error loading homework questions: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  bool _matches(Question q, String query) => [q.textIt, q.textEn, q.textBn]
      .any((text) => (text ?? '').toLowerCase().contains(query));

  void _show(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  void _toggle(HomeworkBuilderProvider builder, Question question) {
    if (!builder.toggle(question)) {
      _show(AppLocalizations.of(context)!
          .hwPickTargetReached(builder.targetCount));
    }
  }

  void _addAll(HomeworkBuilderProvider builder, List<Question> questions) {
    final l10n = AppLocalizations.of(context)!;
    final added = builder.add(questions);
    final allChosen = questions.every((q) => builder.isSelected(q.id));
    _show([
      if (added > 0) l10n.hwPickAdded(added),
      if (!allChosen) l10n.hwPickTargetReached(builder.targetCount),
    ].join('. '));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final lang = Localizations.localeOf(context).languageCode;
    final builder = context.watch<HomeworkBuilderProvider>();
    final query = _search.text.trim().toLowerCase();
    final questions = _questions?.where((q) => _matches(q, query)).toList();
    final title = (widget.card.getLocalizedTitle(lang) ?? '').trim();

    return HomeworkPickerScaffold(
      title: title.isEmpty ? l10n.hwFormQuestions : title,
      body: _failed
          ? AdminMessage.loadFailed(context, _load)
          : questions == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: AdminSearchField(
                        controller: _search,
                        hint: l10n.hwPickSearchQuestion,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    if (questions.isNotEmpty)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: questions
                                  .every((q) => builder.isSelected(q.id))
                              ? TextButton(
                                  onPressed: () => builder
                                      .removeAll(questions.map((q) => q.id)),
                                  child: Text(l10n.hwPickRemoveAll),
                                )
                              : TextButton(
                                  onPressed: () => _addAll(builder, questions),
                                  child: Text(l10n.hwPickSelectAll),
                                ),
                        ),
                      ),
                    Expanded(
                      child: questions.isEmpty
                          ? AdminMessage(
                              icon: Icons.search_off,
                              title: l10n.hwPickNoQuestions,
                            )
                          : ListView.separated(
                              itemCount: questions.length,
                              separatorBuilder: (_, _) => const Divider(
                                height: 1,
                                indent: 16,
                                endIndent: 16,
                              ),
                              itemBuilder: (_, i) => CheckboxListTile(
                                value: builder.isSelected(questions[i].id),
                                onChanged: (_) =>
                                    _toggle(builder, questions[i]),
                                title: Text(questions[i].getText(lang)),
                                subtitle: HomeworkAnswerLabel(questions[i]),
                              ),
                            ),
                    ),
                  ],
                ),
    );
  }
}
