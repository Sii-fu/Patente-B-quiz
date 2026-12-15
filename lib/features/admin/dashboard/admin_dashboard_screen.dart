import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/profile.dart';
import '../../../screens/dashboard/settings_screen.dart';
import '../../../utils/constants.dart';
import '../homework/admin_homework_management_screen.dart';
import '../quizzes/admin_categories_screen.dart';
import '../quizzes/admin_question_search_screen.dart';
import '../services/admin_repository.dart';
import '../users/student_record.dart';
import '../users/user_management_screen.dart';
import '../videos/admin_video_management_screen.dart';
import '../widgets/admin_ui.dart';

/// Admin home: what needs doing today, where to manage each part of the app,
/// and how much content the app holds.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final AdminRepository _repository = AdminRepository();

  Profile? _profile;
  List<StudentRecord> _students = [];
  Map<String, int> _counts = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      _repository.getCurrentUserProfile(),
      _repository.getAllUsers(),
      _repository.getUserDevices(),
      _repository.getContentCounts(),
    ]);
    if (!mounted) return;
    final users = results[1] as List<Map<String, dynamic>>;
    final devices = results[2] as Map<String, Map<String, dynamic>>;
    setState(() {
      _profile = results[0] as Profile?;
      _students = [
        for (final u in users)
          StudentRecord.fromJson(u, device: devices[u['id'].toString()]),
      ].where((s) => !s.isAdmin).toList();
      _counts = results[3] as Map<String, int>;
      _loading = false;
    });
  }

  Future<void> _open(Widget screen) async {
    HapticFeedback.selectionClick();
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) _load();
  }

  Future<void> _logout() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.profileLogout),
        content: Text(l10n.profileLogoutConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.settingsCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.profileLogout),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    HapticFeedback.mediumImpact();
    await Supabase.instance.client.auth.signOut();
    if (mounted) {
      Navigator.pushReplacementNamed(context, AppConstants.routeAuth);
    }
  }

  int _count(String key) => _counts[key] ?? -1;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _header(l10n),
              const SizedBox(height: 16),
              _searchEntry(l10n),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.only(top: 48),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                AdminSectionLabel(l10n.adminNeedsAttention),
                ..._attention(l10n),
                AdminSectionLabel(l10n.adminManage),
                _manageSection(l10n),
                AdminSectionLabel(l10n.adminContentOverview),
                _stats(l10n),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(AppLocalizations l10n) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = _profile?.fullName?.trim();
    return Row(
      children: [
        CircleAvatar(
          radius: 22,
          backgroundColor: scheme.primaryContainer,
          child: Icon(
            Icons.admin_panel_settings,
            color: scheme.onPrimaryContainer,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name == null || name.isEmpty
                    ? l10n.adminDashboardTitle
                    : l10n.adminGreeting(name),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                l10n.adminDashboardTitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.settings_outlined),
          tooltip: l10n.profileSettings,
          onPressed: () => _open(const SettingsScreen()),
        ),
        IconButton(
          icon: const Icon(Icons.logout),
          tooltip: l10n.profileLogout,
          onPressed: _logout,
        ),
      ],
    );
  }

  /// Looks like a search box; opens the full question search.
  Widget _searchEntry(AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: () => _open(const AdminQuestionSearchScreen()),
        child: SizedBox(
          height: 52,
          child: Row(
            children: [
              const SizedBox(width: 16),
              Icon(Icons.search, color: scheme.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.adminFindQuestion,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _attention(AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    final pending = _students
        .where((s) => s.status == UserAccessStatus.pending)
        .length;
    final expiring = _students.where((s) => s.isExpiringSoon).length;
    final sharing = _students.where((s) => s.hasSharingAttempts).length;
    final noEn = _count('missing_en');
    final noBn = _count('missing_bn');

    final items = <Widget>[
      if (pending > 0)
        _AttentionTile(
          count: pending,
          label: l10n.adminAttentionPending,
          icon: Icons.person_add_alt_1,
          color: scheme.error,
          onTap: () => _open(
            const UserManagementScreen(initialFilter: UserFilter.pending),
          ),
        ),
      if (expiring > 0)
        _AttentionTile(
          count: expiring,
          label: l10n.adminAttentionExpiring,
          icon: Icons.event_busy,
          color: Colors.orange.shade800,
          onTap: () => _open(
            const UserManagementScreen(initialFilter: UserFilter.expiring),
          ),
        ),
      if (sharing > 0)
        _AttentionTile(
          count: sharing,
          label: l10n.adminAttentionSharing,
          icon: Icons.phonelink_lock,
          color: Colors.deepPurple,
          onTap: () => _open(const UserManagementScreen()),
        ),
      if (noEn > 0)
        _AttentionTile(
          count: noEn,
          label: l10n.adminAttentionNoEnglish,
          icon: Icons.translate,
          color: scheme.tertiary,
          onTap: () => _open(
            const AdminQuestionSearchScreen(
              initialScope: QuestionScope.noEnglish,
            ),
          ),
        ),
      if (noBn > 0)
        _AttentionTile(
          count: noBn,
          label: l10n.adminAttentionNoBangla,
          icon: Icons.translate,
          color: scheme.tertiary,
          onTap: () => _open(
            const AdminQuestionSearchScreen(
              initialScope: QuestionScope.noBangla,
            ),
          ),
        ),
    ];

    if (items.isEmpty) {
      return [
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: Icon(Icons.check_circle, color: scheme.primary),
            title: Text(l10n.adminAllClear),
          ),
        ),
      ];
    }
    return [
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 72),
              items[i],
            ],
          ],
        ),
      ),
    ];
  }

  Widget _manageSection(AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    final rows = [
      _ManageRow(
        icon: Icons.groups_outlined,
        title: l10n.adminStudents,
        subtitle: l10n.adminStudentsDesc,
        color: Colors.blue,
        onTap: () => _open(const UserManagementScreen()),
      ),
      _ManageRow(
        icon: Icons.menu_book_outlined,
        title: l10n.adminQuizTheoryTitle,
        subtitle: l10n.adminQuizTheoryDesc,
        color: scheme.primary,
        onTap: () => _open(const AdminCategoriesScreen()),
      ),
      _ManageRow(
        icon: Icons.video_library_outlined,
        title: l10n.adminVideos,
        subtitle: l10n.adminVideosDesc,
        color: Colors.purple,
        onTap: () => _open(const AdminVideoManagementScreen()),
      ),
      _ManageRow(
        icon: Icons.assignment_outlined,
        title: l10n.adminHomework,
        subtitle: l10n.adminHomeworkDesc,
        color: Colors.teal,
        onTap: () => _open(const AdminHomeworkManagementScreen()),
      ),
    ];
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 72),
            rows[i],
          ],
        ],
      ),
    );
  }

  Widget _stats(AppLocalizations l10n) {
    final stats = [
      (l10n.adminStatStudents, _students.length, Icons.groups_outlined),
      (l10n.adminStatChapters, _count('chapters'), Icons.folder_outlined),
      (l10n.adminStatCards, _count('cards'), Icons.style_outlined),
      (l10n.adminStatQuestions, _count('questions'), Icons.quiz_outlined),
      (l10n.adminStatVideos, _count('videos'), Icons.play_circle_outline),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth > 520 ? 5 : 3;
        final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, value, icon) in stats)
              SizedBox(
                width: width,
                child: _StatTile(label: label, value: value, icon: icon),
              ),
          ],
        );
      },
    );
  }
}

class _AttentionTile extends StatelessWidget {
  const _AttentionTile({
    required this.count,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final int count;
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      onTap: onTap,
      minTileHeight: 64,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.14),
        child: Icon(icon, color: color, size: 22),
      ),
      title: Text(label),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$count',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}

class _ManageRow extends StatelessWidget {
  const _ManageRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      minTileHeight: 68,
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: color),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;

  /// -1 when the count couldn't be loaded.
  final int value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(height: 8),
          Text(
            value < 0 ? '–' : '$value',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
