import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../widgets/admin_ui.dart';
import 'providers/homework_builder_provider.dart';
import 'widgets/homework_picker_scaffold.dart';
import 'widgets/homework_question_tile.dart';

/// The chosen questions: drag to reorder, or remove.
class AdminHomeworkSelectedScreen extends StatelessWidget {
  const AdminHomeworkSelectedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final lang = Localizations.localeOf(context).languageCode;
    final builder = context.watch<HomeworkBuilderProvider>();
    final questions = builder.selectedQuestions;

    return HomeworkPickerScaffold(
      title: l10n.hwPickViewChosen(questions.length),
      showChosenButton: false,
      body: questions.isEmpty
          ? AdminMessage(
              icon: Icons.quiz_outlined,
              title: l10n.hwFormNoQuestions,
            )
          : ReorderableListView.builder(
              itemCount: questions.length,
              onReorder: builder.reorder,
              itemBuilder: (_, i) {
                final question = questions[i];
                return ListTile(
                  key: ValueKey(question.id),
                  leading: Text(
                    '${i + 1}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  title: Text(
                    question.getText(lang),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Row(
                    children: [
                      HomeworkAnswerLabel(question),
                      if (builder.isAutoFilled(question.id)) ...[
                        const SizedBox(width: 8),
                        Icon(
                          Icons.shuffle,
                          size: 16,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ],
                  ),
                  trailing: IconButton(
                    tooltip: l10n.adminDelete,
                    icon: const Icon(Icons.close),
                    onPressed: () => builder.remove(question.id),
                  ),
                );
              },
            ),
    );
  }
}
