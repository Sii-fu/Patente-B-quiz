import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/homework_set.dart';
import '../../../repositories/homework_repository.dart';
import '../../homework/homework_ui.dart';
import '../widgets/admin_ui.dart';
import 'admin_homework_chapters_screen.dart';
import 'admin_homework_fill_screen.dart';
import 'admin_homework_selected_screen.dart';
import 'providers/homework_builder_provider.dart';
import 'widgets/homework_error_text.dart';
import 'widgets/homework_picker_scaffold.dart';
import 'widgets/homework_target_count_dialog.dart';

/// Create, edit or duplicate a homework on one page. Closes with the state the
/// homework was saved in, so the list can open the right tab.
class AdminHomeworkCreateScreen extends StatefulWidget {
  const AdminHomeworkCreateScreen({
    super.key,
    this.editingHomework,
    this.copyOf,
  });

  /// Must be the route's name: the question picker returns to it.
  static const route = 'admin-homework-form';

  final HomeworkSet? editingHomework;
  final HomeworkSet? copyOf;

  @override
  State<AdminHomeworkCreateScreen> createState() =>
      _AdminHomeworkCreateScreenState();
}

class _AdminHomeworkCreateScreenState extends State<AdminHomeworkCreateScreen> {
  static const _openForHours = [6, 12, 24, 48, 72, 168];

  final HomeworkRepository _repository = HomeworkRepository();
  late final HomeworkBuilderProvider _builder = HomeworkBuilderProvider(
    repository: _repository,
    editingHomework: widget.editingHomework,
    copyOf: widget.copyOf,
  );
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _title = TextEditingController();
  final TextEditingController _note = TextEditingController();

  bool _startNow = true;
  DateTime? _startAt;

  /// Quick choice counted from the start; null when [_customEndAt] is used.
  int? _openFor = 24;
  DateTime? _customEndAt;
  int _timeLimit = 20;
  bool _shuffle = true;
  bool _retry = true;

  bool _saving = false;
  bool _prefilled = false;
  late String _savedForm;

  @override
  void initState() {
    super.initState();
    _builder.load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    _prefilled = true;
    _prefill();
    _savedForm = _formState;
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    _builder.dispose();
    super.dispose();
  }

  void _prefill() {
    final source = widget.editingHomework ?? widget.copyOf;
    if (source == null) return;
    final isCopy = widget.editingHomework == null;
    _title.text = isCopy
        ? AppLocalizations.of(context)!.hwAdminCopyOf(source.title)
        : source.title;
    _note.text = source.description ?? '';
    _timeLimit = source.timeLimitMinutes;
    _shuffle = source.shuffleQuestions;
    _retry = source.retryAllowed;

    final start = source.startsAt?.toLocal();
    final end = source.endsAt?.toLocal();
    if (!isCopy && start != null) {
      // An unpublished homework whose start has passed starts on publishing,
      // so students always get the full time.
      _startNow =
          !_builder.isAlreadyPublished && !start.isAfter(DateTime.now());
      _startAt = start;
    }
    if (start != null && end != null) {
      final length = end.difference(start);
      if (length.inMinutes % 60 == 0 && _openForHours.contains(length.inHours)) {
        _openFor = length.inHours;
      } else if (!isCopy) {
        _openFor = null;
        _customEndAt = end;
      }
    }
  }

  DateTime get _effectiveStart =>
      _startNow || _startAt == null ? DateTime.now() : _startAt!;

  DateTime get _effectiveEnd => _openFor == null
      ? _customEndAt!
      : _effectiveStart.add(Duration(hours: _openFor!));

  /// Everything on the form except the questions, to notice unsaved changes.
  String get _formState => [
        _title.text.trim(),
        _note.text.trim(),
        _startNow,
        _startAt,
        _openFor,
        _customEndAt,
        _timeLimit,
        _shuffle,
        _retry,
      ].join('|');

  bool get _hasChanges =>
      _formState != _savedForm || _builder.hasUnsavedQuestions;

  // ── Dates ─────────────────────────────────────────────────────────────────

  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final now = DateTime.now();
    var first = DateTime(now.year, now.month, now.day);
    if (initial.isBefore(first)) first = initial;
    final date = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: DateTime(now.year + 5),
      initialDate: initial,
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _pickStart() async {
    final picked = await _pickDateTime(_effectiveStart);
    if (picked != null && mounted) setState(() => _startAt = picked);
  }

  Future<void> _pickEnd() async {
    final picked = await _pickDateTime(_effectiveEnd);
    if (picked == null || !mounted) return;
    setState(() {
      _openFor = null;
      _customEndAt = picked;
    });
  }

  // ── Questions ─────────────────────────────────────────────────────────────

  Future<void> _changeTarget() async {
    final value = await showHomeworkTargetCountDialog(
      context,
      initialCount: _builder.targetCount,
    );
    if (value != null) _builder.setTargetCount(value);
  }

  Future<void> _autoFill() async {
    final choice = await Navigator.push<HomeworkFillChoice>(
      context,
      MaterialPageRoute(
        builder: (_) => AdminHomeworkFillScreen(
          missingCount: _builder.targetCount - _builder.selectedCount,
          initialChapterIds: _builder.fillChapterIds,
        ),
      ),
    );
    if (choice == null || !mounted) return;
    try {
      final added =
          await _builder.autoFill(choice.chapterIds, all: choice.all);
      if (mounted && !_builder.reachedTarget) {
        _show(AppLocalizations.of(context)!.hwFillNotEnough(added));
      }
    } catch (e) {
      debugPrint('Error filling homework questions: $e');
      if (mounted) _show(homeworkErrorText(context, e));
    }
  }

  // ── Saving ────────────────────────────────────────────────────────────────

  void _show(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.hwFormKeepEditing),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _save({required bool publish}) async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context)!;
    final published = _builder.isAlreadyPublished;
    if (!_formKey.currentState!.validate()) {
      _show(l10n.hwFormTitleRequired);
      return;
    }
    if (_builder.selectedCount == 0) return _show(l10n.hwFormNoQuestions);
    if (!_effectiveEnd.isAfter(_effectiveStart)) {
      return _show(l10n.hwFormEndBeforeStart);
    }
    if (publish && !published && !_effectiveEnd.isAfter(DateTime.now())) {
      return _show(l10n.hwFormEndPassed);
    }

    final submissions = widget.editingHomework?.submissionCount ?? 0;
    if (submissions > 0 && _builder.questionsChanged) {
      final ok = await _confirm(
        title: l10n.hwFormChangedTitle,
        message: l10n.hwFormAlreadyDone(submissions),
        action: l10n.hwFormSaveChanges,
      );
      if (!ok || !mounted) return;
    }
    if (publish && !published && !_builder.reachedTarget) {
      final ok = await _confirm(
        title: l10n.hwFormFewerTitle,
        message: l10n.hwFormFewerMessage(
          _builder.targetCount,
          _builder.selectedCount,
        ),
        action: l10n.hwFormPublish,
      );
      if (!ok || !mounted) return;
    }

    setState(() => _saving = true);
    // Taken after the questions above, which can stay open for a while.
    final start = _effectiveStart;
    final end = _effectiveEnd;
    final note = _note.text.trim();
    try {
      await _repository.saveHomework(
        homeworkSetId: widget.editingHomework?.id,
        title: _title.text.trim(),
        description: note.isEmpty ? null : note,
        timeLimitMinutes: _timeLimit,
        startNow: _startNow,
        startsAt: start,
        endsAt: end,
        shuffleQuestions: _shuffle,
        retryAllowed: _retry,
        isDraft: !publish,
        questionIds: _builder.selectedQuestionIds,
      );
      if (!mounted) return;
      _show(
        !publish
            ? l10n.hwFormDraftSaved
            : published
                ? l10n.hwFormChangesSaved
                : l10n.hwFormPublished,
      );
      final now = DateTime.now();
      Navigator.pop(
        context,
        !publish
            ? HomeworkLifecycle.draft
            : start.isAfter(now)
                ? HomeworkLifecycle.upcoming
                : end.isAfter(now)
                    ? HomeworkLifecycle.active
                    : HomeworkLifecycle.completed,
      );
    } catch (e) {
      debugPrint('Error saving homework: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      _show('${l10n.hwFormNotSaved} ${homeworkErrorText(context, e)}');
    }
  }

  Future<void> _onBack() async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context)!;
    final navigator = Navigator.of(context);
    if (_builder.isLoading || _builder.loadFailed || !_hasChanges) {
      navigator.pop();
      return;
    }
    final leave = await _confirm(
      title: l10n.hwFormDiscardTitle,
      message: l10n.hwFormDiscardMessage,
      action: l10n.hwFormLeave,
    );
    if (leave && mounted) navigator.pop();
  }

  // ── UI ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ChangeNotifierProvider.value(
      value: _builder,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _onBack();
        },
        child: Consumer<HomeworkBuilderProvider>(
          builder: (context, builder, _) {
            final ready = !builder.isLoading && !builder.loadFailed;
            return Scaffold(
              appBar: AppBar(
                title: Text(
                  widget.editingHomework == null
                      ? l10n.hwAdminNew
                      : l10n.hwAdminEditTitle,
                ),
              ),
              body: builder.loadFailed
                  ? AdminMessage.loadFailed(context, builder.load)
                  : ready
                      ? _form(context, builder, l10n)
                      : const Center(child: CircularProgressIndicator()),
              bottomNavigationBar: ready ? _saveBar(builder, l10n) : null,
            );
          },
        ),
      ),
    );
  }

  Widget _form(
    BuildContext context,
    HomeworkBuilderProvider builder,
    AppLocalizations l10n,
  ) {
    final theme = Theme.of(context);
    final hint = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return Form(
      key: _formKey,
      // Not a lazy list: the title field must exist to be checked on saving.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.hwFormTitle),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? l10n.hwFormTitleRequired
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _note,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.hwFormDescription),
            ),
            AdminSectionLabel(l10n.hwFormWhen),
            _card([
              if (!builder.isAlreadyPublished)
                SwitchListTile(
                  title: Text(l10n.hwFormStartNow),
                  value: _startNow,
                  onChanged: (value) => setState(() {
                    _startNow = value;
                    if (!value) _startAt ??= DateTime.now();
                  }),
                ),
              if (!_startNow)
                ListTile(
                  title: Text(l10n.hwFormStartsAt),
                  subtitle: Text(formatHomeworkTime(context, _effectiveStart)),
                  trailing: const Icon(Icons.edit_calendar_outlined),
                  onTap: _pickStart,
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(l10n.hwFormOpenFor, style: theme.textTheme.bodyLarge),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final hours in _openForHours)
                      ChoiceChip(
                        label: Text(
                          hours < 24
                              ? l10n.hwFormHours(hours)
                              : hours == 24
                                  ? l10n.hwFormOneDay
                                  : l10n.hwFormDays(hours ~/ 24),
                        ),
                        showCheckmark: false,
                        selected: _openFor == hours,
                        onSelected: (_) => setState(() => _openFor = hours),
                      ),
                  ],
                ),
              ),
              ListTile(
                title: Text(l10n.hwFormEndsAt),
                subtitle: Text(formatHomeworkTime(context, _effectiveEnd)),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: _pickEnd,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Text(l10n.hwFormPhoneTime, style: hint),
              ),
            ]),
            AdminSectionLabel(l10n.hwFormQuestions),
            _questionsCard(context, builder, l10n),
            AdminSectionLabel(l10n.hwFormRules),
            _card([
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child:
                    Text(l10n.hwFormTimeLimit, style: theme.textTheme.bodyLarge),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final minutes
                        in {10, 20, 30, 40, 50, 60, _timeLimit}.toList()
                          ..sort())
                      ChoiceChip(
                        label: Text(l10n.hwFormMinutes(minutes)),
                        showCheckmark: false,
                        selected: _timeLimit == minutes,
                        onSelected: (_) => setState(() => _timeLimit = minutes),
                      ),
                  ],
                ),
              ),
              SwitchListTile(
                title: Text(l10n.hwFormShuffle),
                subtitle: Text(l10n.hwFormShuffleHint),
                value: _shuffle,
                onChanged: (value) => setState(() => _shuffle = value),
              ),
              SwitchListTile(
                title: Text(l10n.hwFormRetry),
                subtitle: Text(l10n.hwFormRetryHint),
                value: _retry,
                onChanged: (value) => setState(() => _retry = value),
              ),
            ]),
            if (builder.isAlreadyPublished) ...[
              const SizedBox(height: 16),
              TextButton(
                onPressed: _saving ? null : () => _save(publish: false),
                child: Text(l10n.hwFormMoveToDrafts),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _card(List<Widget> children) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );

  Widget _questionsCard(
    BuildContext context,
    HomeworkBuilderProvider builder,
    AppLocalizations l10n,
  ) {
    final theme = Theme.of(context);
    return _card([
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
        child: Row(
          children: [
            Expanded(
              child: Text(
                l10n.hwFormChosen(builder.selectedCount, builder.targetCount),
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            TextButton(
              onPressed: _changeTarget,
              child: Text(l10n.hwFormChangeTarget),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinearProgressIndicator(
              value: (builder.selectedCount / builder.targetCount)
                  .clamp(0.0, 1.0),
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
              onPressed: () => pushHomeworkPicker(
                context,
                const AdminHomeworkChaptersScreen(),
              ),
              icon: const Icon(Icons.checklist),
              label: Text(l10n.hwFormChoose),
            ),
            if (!builder.reachedTarget) ...[
              const SizedBox(height: 4),
              OutlinedButton.icon(
                onPressed: builder.isFilling ? null : _autoFill,
                icon: builder.isFilling
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.shuffle),
                label: Text(l10n.hwFormAutoFill),
              ),
            ],
            if (builder.selectedCount > 0) ...[
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => pushHomeworkPicker(
                  context,
                  const AdminHomeworkSelectedScreen(),
                ),
                child: Text(l10n.hwFormViewChosen),
              ),
            ],
          ],
        ),
      ),
    ]);
  }

  Widget _saveBar(HomeworkBuilderProvider builder, AppLocalizations l10n) {
    final main = FilledButton(
      onPressed: _saving ? null : () => _save(publish: true),
      child: _saving
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(
              builder.isAlreadyPublished
                  ? l10n.hwFormSaveChanges
                  : l10n.hwFormPublish,
            ),
    );
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              if (!builder.isAlreadyPublished) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => _save(publish: false),
                    child: Text(l10n.hwFormSaveDraft),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(child: main),
            ],
          ),
        ),
      ),
    );
  }
}
