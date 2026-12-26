import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/theory_chapter.dart';
import '../../../repositories/homework_repository.dart';
import '../widgets/admin_ui.dart';

/// The chapters random questions may come from.
class HomeworkFillChoice {
  const HomeworkFillChoice(this.chapterIds, {required this.all});

  final Set<int> chapterIds;

  /// Every chapter is chosen.
  final bool all;
}

/// Asks which chapters the random questions should come from. Returns null
/// when the admin goes back.
class AdminHomeworkFillScreen extends StatefulWidget {
  const AdminHomeworkFillScreen({
    super.key,
    required this.missingCount,
    this.initialChapterIds = const {},
  });

  /// How many questions will be added.
  final int missingCount;

  /// Chapters chosen the last time.
  final Set<int> initialChapterIds;

  @override
  State<AdminHomeworkFillScreen> createState() =>
      _AdminHomeworkFillScreenState();
}

class _AdminHomeworkFillScreenState extends State<AdminHomeworkFillScreen> {
  final HomeworkRepository _repository = HomeworkRepository();
  late final Set<int> _chosen = {...widget.initialChapterIds};

  List<TheoryChapter>? _chapters;
  bool _failed = false;

  bool get _allChosen =>
      _chapters != null &&
      _chapters!.isNotEmpty &&
      _chosen.length == _chapters!.length;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      final rows = await _repository.getTheoryChapters();
      if (!mounted) return;
      setState(() {
        _chapters = rows;
        // A chapter may have been deleted since the last time.
        _chosen.retainAll(rows.map((c) => c.id).toSet());
      });
    } catch (e) {
      debugPrint('Error loading chapters for random questions: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _toggle(int id) => setState(() {
        if (!_chosen.remove(id)) _chosen.add(id);
      });

  void _toggleAll() => setState(() {
        if (_allChosen) {
          _chosen.clear();
        } else {
          _chosen.addAll(_chapters!.map((c) => c.id));
        }
      });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final chapters = _chapters;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.hwFillTitle)),
      body: _failed
          ? AdminMessage.loadFailed(context, _load)
          : chapters == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Text(
                        l10n.hwFillInfo(widget.missingCount),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    CheckboxListTile(
                      controlAffinity: ListTileControlAffinity.leading,
                      tristate: true,
                      value: _allChosen
                          ? true
                          : _chosen.isEmpty
                              ? false
                              : null,
                      onChanged: (_) => _toggleAll(),
                      title: Text(
                        l10n.hwFillAll,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Divider(height: 1),
                    for (final chapter in chapters)
                      CheckboxListTile(
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _chosen.contains(chapter.id),
                        onChanged: (_) => _toggle(chapter.id),
                        title: Text(
                          '${chapter.id}. ${chapter.getLocalizedName(lang)}',
                        ),
                      ),
                  ],
                ),
      bottomNavigationBar: Material(
        color: theme.colorScheme.surfaceContainer,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.hwFillChosen(_chosen.length),
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: chapters == null || _chosen.isEmpty
                      ? null
                      : () => Navigator.pop(
                            context,
                            HomeworkFillChoice(_chosen, all: _allChosen),
                          ),
                  icon: const Icon(Icons.shuffle),
                  label: Text(l10n.hwFillAction),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
