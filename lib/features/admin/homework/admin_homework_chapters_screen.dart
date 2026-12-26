import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/theory_chapter.dart';
import '../../../repositories/homework_repository.dart';
import '../widgets/admin_ui.dart';
import 'admin_homework_cards_screen.dart';
import 'widgets/homework_picker_scaffold.dart';

/// Question picker, step 1: the chapter.
class AdminHomeworkChaptersScreen extends StatefulWidget {
  const AdminHomeworkChaptersScreen({super.key});

  @override
  State<AdminHomeworkChaptersScreen> createState() =>
      _AdminHomeworkChaptersScreenState();
}

class _AdminHomeworkChaptersScreenState
    extends State<AdminHomeworkChaptersScreen> {
  final HomeworkRepository _repository = HomeworkRepository();
  final TextEditingController _search = TextEditingController();

  List<TheoryChapter>? _chapters;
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
      final rows = await _repository.getTheoryChapters();
      if (mounted) setState(() => _chapters = rows);
    } catch (e) {
      debugPrint('Error loading homework chapters: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final query = _search.text.trim().toLowerCase();
    final chapters = _chapters
        ?.where((c) => c.getLocalizedName(lang).toLowerCase().contains(query))
        .toList();

    return HomeworkPickerScaffold(
      title: l10n.hwPickChapter,
      body: _failed
          ? AdminMessage.loadFailed(context, _load)
          : chapters == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: AdminSearchField(
                        controller: _search,
                        hint: l10n.hwPickSearchChapter,
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    Expanded(
                      child: ListView.separated(
                        itemCount: chapters.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, indent: 72),
                        itemBuilder: (_, i) => ListTile(
                          leading: CircleAvatar(
                            backgroundColor:
                                theme.colorScheme.surfaceContainerHighest,
                            foregroundColor: theme.colorScheme.onSurface,
                            child: Text('${chapters[i].id}'),
                          ),
                          title: Text(chapters[i].getLocalizedName(lang)),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => pushHomeworkPicker(
                            context,
                            AdminHomeworkCardsScreen(chapter: chapters[i]),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}
