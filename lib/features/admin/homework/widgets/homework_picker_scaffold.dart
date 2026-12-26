import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../l10n/app_localizations.dart';
import '../admin_homework_create_screen.dart';
import '../admin_homework_selected_screen.dart';
import '../providers/homework_builder_provider.dart';

/// Opens a picker screen that shares the form's [HomeworkBuilderProvider].
Future<void> pushHomeworkPicker(BuildContext context, Widget screen) {
  final builder = context.read<HomeworkBuilderProvider>();
  return Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) =>
          ChangeNotifierProvider.value(value: builder, child: screen),
    ),
  );
}

/// Frame of the question picker screens: how many are chosen so far, a way to
/// see them, and Done, which goes straight back to the form.
class HomeworkPickerScaffold extends StatelessWidget {
  const HomeworkPickerScaffold({
    super.key,
    required this.title,
    required this.body,
    this.showChosenButton = true,
  });

  final String title;
  final Widget body;
  final bool showChosenButton;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final builder = context.watch<HomeworkBuilderProvider>();
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: body,
      bottomNavigationBar: Material(
        color: theme.colorScheme.surfaceContainer,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(
                value: (builder.selectedCount / builder.targetCount)
                    .clamp(0.0, 1.0),
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.hwFormChosen(
                              builder.selectedCount,
                              builder.targetCount,
                            ),
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          if (showChosenButton && builder.selectedCount > 0)
                            TextButton(
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(48, 40),
                                alignment: Alignment.centerLeft,
                              ),
                              onPressed: () => pushHomeworkPicker(
                                context,
                                const AdminHomeworkSelectedScreen(),
                              ),
                              child: Text(l10n.hwFormViewChosen),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed: () => Navigator.popUntil(
                        context,
                        ModalRoute.withName(AdminHomeworkCreateScreen.route),
                      ),
                      child: Text(l10n.hwPickDone),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
