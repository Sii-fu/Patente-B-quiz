import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/homework_results.dart';
import '../../../models/homework_set.dart';
import '../../../repositories/homework_repository.dart';
import '../widgets/admin_ui.dart';
import 'admin_homework_create_screen.dart';
import 'admin_homework_results_screen.dart';
import 'widgets/admin_homework_card.dart';

/// The admin homework list, one tab per state.
class AdminHomeworkManagementScreen extends StatefulWidget {
  const AdminHomeworkManagementScreen({super.key});

  @override
  State<AdminHomeworkManagementScreen> createState() =>
      _AdminHomeworkManagementScreenState();
}

class _AdminHomeworkManagementScreenState
    extends State<AdminHomeworkManagementScreen>
    with SingleTickerProviderStateMixin {
  static const _tabs = [
    HomeworkLifecycle.active,
    HomeworkLifecycle.upcoming,
    HomeworkLifecycle.draft,
    HomeworkLifecycle.completed,
  ];

  final HomeworkRepository _repository = HomeworkRepository();
  late final TabController _tabController =
      TabController(length: _tabs.length, vsync: this);

  List<HomeworkSet> _all = [];
  Map<String, HomeworkProgressCount> _progress = {};
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load(chooseTab: true);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false, bool chooseTab = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final (all, progress) = await (
        _repository.getHomeworkSets(),
        _repository.getHomeworkProgress(),
      ).wait;
      if (!mounted) return;
      setState(() {
        _all = all;
        _progress = progress;
        _loading = false;
        _failed = false;
      });
      if (chooseTab) {
        // Open on the first tab that has something in it.
        final first = _tabs.indexWhere((t) => _itemsFor(t).isNotEmpty);
        if (first > 0) _tabController.index = first;
      }
    } catch (e) {
      debugPrint('Error loading homework list: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  List<HomeworkSet> _itemsFor(HomeworkLifecycle tab) {
    final items = _all.where((h) => h.lifecycle == tab).toList();
    switch (tab) {
      case HomeworkLifecycle.active: // closing first
        items.sort((a, b) => (a.endsAt ?? DateTime(9999))
            .compareTo(b.endsAt ?? DateTime(9999)));
      case HomeworkLifecycle.upcoming: // opening first
        items.sort((a, b) => (a.startsAt ?? a.createdAt)
            .compareTo(b.startsAt ?? b.createdAt));
      case HomeworkLifecycle.draft:
        items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case HomeworkLifecycle.completed: // latest first
        items.sort((a, b) =>
            (b.endsAt ?? b.createdAt).compareTo(a.endsAt ?? a.createdAt));
    }
    return items;
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  Future<void> _openForm({HomeworkSet? edit, HomeworkSet? copyOf}) async {
    HapticFeedback.selectionClick();
    final saved = await Navigator.push<HomeworkLifecycle>(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: AdminHomeworkCreateScreen.route),
        builder: (_) => AdminHomeworkCreateScreen(
          editingHomework: edit,
          copyOf: copyOf,
        ),
      ),
    );
    if (saved == null || !mounted) return;
    _tabController.animateTo(_tabs.indexOf(saved));
    _load(quiet: true);
  }

  void _openResults(HomeworkSet homework) {
    HapticFeedback.selectionClick();
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => AdminHomeworkResultsScreen(homework: homework),
      ),
    );
  }

  Future<void> _delete(HomeworkSet homework) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await confirmAdminDelete(
      context,
      title: l10n.hwAdminDeleteTitle,
      itemName: homework.title,
    );
    if (!confirmed) return;
    final ok = await _repository.deleteHomework(homework.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? l10n.hwAdminDeleted : l10n.hwAdminDeleteFailed),
      ),
    );
    if (ok) _load(quiet: true);
  }

  // ── UI ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bar = Theme.of(context).appBarTheme.foregroundColor;

    String label(HomeworkLifecycle tab) => switch (tab) {
          HomeworkLifecycle.active => l10n.hwAdminActive,
          HomeworkLifecycle.upcoming => l10n.hwAdminScheduled,
          HomeworkLifecycle.draft => l10n.hwAdminDrafts,
          HomeworkLifecycle.completed => l10n.hwAdminEnded,
        };

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.homeworkTitle),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          labelColor: bar,
          unselectedLabelColor: bar?.withValues(alpha: 0.8),
          indicatorColor: bar,
          dividerColor: Colors.transparent,
          tabs: [
            for (final tab in _tabs)
              Tab(
                text: _loading || _failed
                    ? label(tab)
                    : '${label(tab)} (${_itemsFor(tab).length})',
              ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: Text(l10n.hwAdminNew),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _failed
              ? AdminMessage.loadFailed(context, _load)
              : TabBarView(
                  controller: _tabController,
                  children: [for (final tab in _tabs) _list(tab, l10n)],
                ),
    );
  }

  Widget _list(HomeworkLifecycle tab, AppLocalizations l10n) {
    final items = _itemsFor(tab);
    return RefreshIndicator(
      onRefresh: () => _load(quiet: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          if (items.isEmpty)
            AdminMessage(
              icon: Icons.assignment_outlined,
              title: switch (tab) {
                HomeworkLifecycle.active => l10n.hwAdminNoActive,
                HomeworkLifecycle.upcoming => l10n.hwAdminNoScheduled,
                HomeworkLifecycle.draft => l10n.hwAdminNoDrafts,
                HomeworkLifecycle.completed => l10n.hwAdminNoEnded,
              },
            ),
          for (final homework in items)
            AdminHomeworkCard(
              homework: homework,
              progress: _progress[homework.id],
              onEdit: () => _openForm(edit: homework),
              onDuplicate: () => _openForm(copyOf: homework),
              onDelete: () => _delete(homework),
              onResults: () => _openResults(homework),
            ),
        ],
      ),
    );
  }
}
