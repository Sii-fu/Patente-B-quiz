import 'dart:async';

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../screens/theory/edit_question_screen.dart';
import '../services/admin_repository.dart';
import '../widgets/admin_ui.dart';

/// Which questions the search is limited to.
enum QuestionScope { all, noEnglish, noBangla }

/// Finds any question in the app by its text or ID, without walking the
/// chapter → card → question tree. Tapping a result opens the editor.
class AdminQuestionSearchScreen extends StatefulWidget {
  const AdminQuestionSearchScreen({
    super.key,
    this.initialScope = QuestionScope.all,
  });

  final QuestionScope initialScope;

  @override
  State<AdminQuestionSearchScreen> createState() =>
      _AdminQuestionSearchScreenState();
}

class _AdminQuestionSearchScreenState extends State<AdminQuestionSearchScreen> {
  static const int _limit = 100;

  final AdminRepository _repository = AdminRepository();
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;
  int _requestId = 0;

  late QuestionScope _scope = widget.initialScope;
  Map<int, Map<String, dynamic>> _cards = {};
  List<Map<String, dynamic>> _results = [];
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _repository.getCardsBySubtopic().then((cards) {
      if (mounted) setState(() => _cards = cards);
    });
    if (_scope != QuestionScope.all) _run();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  String get _term => _search.text.trim();

  /// A search runs once there is something to search for: 2+ letters, a
  /// numeric ID, or a "missing translation" filter.
  bool get _canSearch =>
      _scope != QuestionScope.all ||
      _term.length >= 2 ||
      int.tryParse(_term) != null;

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _run);
    setState(() {});
  }

  Future<void> _run() async {
    _debounce?.cancel();
    final id = ++_requestId;
    if (!_canSearch) {
      setState(() {
        _results = [];
        _loading = false;
        _failed = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final results = await _repository.searchAllQuestions(
        query: _term,
        missing: switch (_scope) {
          QuestionScope.noEnglish => 'en',
          QuestionScope.noBangla => 'bn',
          QuestionScope.all => null,
        },
        limit: _limit,
      );
      if (!mounted || id != _requestId) return;
      setState(() {
        _results = results;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Question search failed: $e');
      if (!mounted || id != _requestId) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _setScope(QuestionScope scope) {
    setState(() => _scope = scope);
    _run();
  }

  Future<void> _open(Map<String, dynamic> question) async {
    final subtopicId = question['subtopic_id'] as int?;
    if (subtopicId == null) return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditQuestionScreen(
          question: question,
          subtopicId: subtopicId,
        ),
      ),
    );
    if (saved == true) _run();
  }

  String _text(Map<String, dynamic> row, String field, String lang) {
    final value = row['${field}_$lang'] as String?;
    if (value != null && value.trim().isNotEmpty) return value.trim();
    return (row['${field}_it'] as String? ?? '').trim();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.adminFindQuestion)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: AdminSearchField(
              controller: _search,
              hint: l10n.adminFindQuestionHint,
              autofocus: widget.initialScope == QuestionScope.all,
              onChanged: _onChanged,
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              children: [
                _chip(QuestionScope.all, l10n.adminFilterAll),
                _chip(QuestionScope.noEnglish, l10n.adminFilterNoEnglish),
                _chip(QuestionScope.noBangla, l10n.adminFilterNoBangla),
              ],
            ),
          ),
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: _body(l10n)),
        ],
      ),
    );
  }

  Widget _chip(QuestionScope scope, String label) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: _scope == scope,
      onSelected: (_) => _setScope(scope),
    ),
  );

  Widget _body(AppLocalizations l10n) {
    if (_failed) return AdminMessage.loadFailed(context, _run);
    if (!_canSearch) {
      return AdminMessage(
        icon: Icons.manage_search,
        title: l10n.adminFindQuestion,
        message: l10n.adminFindQuestionIntro,
      );
    }
    if (_results.isEmpty) {
      if (_loading) return const SizedBox.shrink();
      return AdminMessage(
        icon: Icons.search_off,
        title: l10n.adminSearchNoResults,
        message: l10n.adminSearchNoResultsHint,
      );
    }

    final lang = Localizations.localeOf(context).languageCode;
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 32),
      itemCount: _results.length + (_results.length >= _limit ? 1 : 0),
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 16),
      itemBuilder: (context, index) {
        if (index == _results.length) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              l10n.adminShowingFirst(_limit),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          );
        }
        return _resultTile(_results[index], lang, l10n);
      },
    );
  }

  Widget _resultTile(
    Map<String, dynamic> q,
    String lang,
    AppLocalizations l10n,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isTrue = q['is_true'] as bool? ?? true;
    final card = _cards[q['subtopic_id']];
    final missingEn = (q['text_en'] as String? ?? '').trim().isEmpty;
    final missingBn = (q['text_bn'] as String? ?? '').trim().isEmpty;

    final where = card == null
        ? l10n.adminNotLinked
        : '${l10n.adminChapterNumber(card['chapter_id'] as int)} · '
              '${_text(card, 'title', lang)}';

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      onTap: () => _open(q),
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: (isTrue ? Colors.green : scheme.error).withValues(
          alpha: 0.12,
        ),
        child: Text(
          isTrue ? 'V' : 'F',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: isTrue ? Colors.green.shade700 : scheme.error,
          ),
        ),
      ),
      title: Text(
        _text(q, 'text', 'it'),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '#${q['id']} · $where',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (missingEn) _badge(l10n.adminFilterNoEnglish),
            if (missingBn) _badge(l10n.adminFilterNoBangla),
          ],
        ),
      ),
      trailing: const Icon(Icons.edit_outlined),
    );
  }

  Widget _badge(String text) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, color: scheme.onTertiaryContainer),
      ),
    );
  }
}
