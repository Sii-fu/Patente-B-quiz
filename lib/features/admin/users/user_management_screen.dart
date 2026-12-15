import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../l10n/app_localizations.dart';
import '../services/admin_repository.dart';
import 'student_actions.dart';
import 'student_record.dart';
import 'user_detail_screen.dart';

enum UserFilter { all, pending, active, expiring, expired, revoked }

enum UserSort { attention, newest, name, expiry }

/// Admin: every student, with the work that needs doing first.
///
/// Pending approvals and expiring/expired access float to the top, each row
/// carries its one obvious action (Approve / Renew), and the full student page
/// holds everything else.
class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({
    super.key,
    this.previewStudents,
    this.initialFilter = UserFilter.all,
  });

  /// The filter chip selected when the screen opens.
  final UserFilter initialFilter;

  /// Shows these instead of loading from the server (layout tests only).
  @visibleForTesting
  final List<StudentRecord>? previewStudents;

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  final AdminRepository _repository = AdminRepository();
  late final StudentActions _actions = StudentActions(_repository);
  final TextEditingController _searchController = TextEditingController();

  List<StudentRecord> _all = [];
  late UserFilter _filter = widget.initialFilter;
  UserSort _sort = UserSort.attention;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final preview = widget.previewStudents;
    if (preview != null) {
      _all = preview;
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    final results = await Future.wait([
      _repository.getAllUsers(),
      _repository.getUserDevices(),
    ]);
    if (!mounted) return;
    final users = results[0] as List<Map<String, dynamic>>;
    final devices = results[1] as Map<String, Map<String, dynamic>>;
    setState(() {
      _all = [
        for (final u in users)
          StudentRecord.fromJson(u, device: devices[u['id'].toString()]),
      ];
      _loading = false;
      // getAllUsers returns [] on error; the admin is always in the list, so
      // an empty result means the request failed.
      _failed = users.isEmpty;
    });
  }

  // ── Filtering & sorting ───────────────────────────────────────────────────

  bool _inFilter(StudentRecord s, UserFilter f) {
    switch (f) {
      case UserFilter.all:
        return true;
      case UserFilter.pending:
        return s.status == UserAccessStatus.pending;
      case UserFilter.active:
        return s.status == UserAccessStatus.active;
      case UserFilter.expiring:
        return s.isExpiringSoon;
      case UserFilter.expired:
        return s.status == UserAccessStatus.expired;
      case UserFilter.revoked:
        return s.status == UserAccessStatus.revoked;
    }
  }

  int _count(UserFilter f) =>
      _all.where((s) => !s.isAdmin && _inFilter(s, f)).length;

  bool _matches(StudentRecord s, String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    if (s.name.toLowerCase().contains(q) ||
        (s.email?.toLowerCase().contains(q) ?? false) ||
        s.phone.toLowerCase().contains(q)) {
      return true;
    }
    // "3401234" finds "+39 340 1234".
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.isNotEmpty &&
        s.phone.replaceAll(RegExp(r'[^0-9]'), '').contains(digits);
  }

  /// Lower = more urgent.
  int _urgency(StudentRecord s) {
    if (s.isAdmin) return 9;
    if (s.status == UserAccessStatus.pending) return 0;
    if (s.isExpiringSoon) return 1;
    if (s.status == UserAccessStatus.expired) return 2;
    if (s.status == UserAccessStatus.active) return 3;
    return 4; // revoked
  }

  List<StudentRecord> get _visible {
    final query = _searchController.text.trim();
    final list = _all
        .where((s) => (_filter == UserFilter.all || !s.isAdmin))
        .where((s) => _inFilter(s, _filter) && _matches(s, query))
        .toList();

    int byName(StudentRecord a, StudentRecord b) =>
        a.name.toLowerCase().compareTo(b.name.toLowerCase());
    int byNewest(StudentRecord a, StudentRecord b) =>
        (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0));
    int byExpiry(StudentRecord a, StudentRecord b) {
      // Lifetime and never-approved go last.
      final ea = a.verifiedUntil ?? DateTime(9999);
      final eb = b.verifiedUntil ?? DateTime(9999);
      return ea.compareTo(eb);
    }

    switch (_sort) {
      case UserSort.attention:
        list.sort((a, b) {
          final u = _urgency(a).compareTo(_urgency(b));
          if (u != 0) return u;
          if (_urgency(a) == 0) return byNewest(b, a); // oldest request first
          if (_urgency(a) <= 2) return byExpiry(a, b);
          return byName(a, b);
        });
      case UserSort.newest:
        list.sort(byNewest);
      case UserSort.name:
        list.sort(byName);
      case UserSort.expiry:
        list.sort(byExpiry);
    }
    return list;
  }

  void _setFilter(UserFilter f) {
    HapticFeedback.selectionClick();
    setState(() => _filter = f);
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  Future<void> _grant(StudentRecord s) async {
    if (await _actions.grantAccess(context, s)) _load(quiet: true);
  }

  Future<void> _open(StudentRecord s) async {
    HapticFeedback.selectionClick();
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => UserDetailScreen(student: s)),
    );
    if (changed == true && mounted) _load(quiet: true);
  }

  // ── UI ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final pending = _count(UserFilter.pending);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.adminStudents),
        actions: [
          PopupMenuButton<UserSort>(
            tooltip: l10n.adminSortBy,
            icon: const Icon(Icons.sort_rounded),
            initialValue: _sort,
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (_) => [
              _sortItem(UserSort.attention, l10n.adminSortAttention),
              _sortItem(UserSort.newest, l10n.adminSortNewest),
              _sortItem(UserSort.name, l10n.adminSortName),
              _sortItem(UserSort.expiry, l10n.adminSortExpiry),
            ],
          ),
          IconButton(
            tooltip: l10n.retry,
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SearchBar(
              controller: _searchController,
              hintText: l10n.adminSearchUsers,
              elevation: const WidgetStatePropertyAll(0),
              backgroundColor: WidgetStatePropertyAll(
                theme.colorScheme.surfaceContainerHigh,
              ),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 16),
              ),
              leading: const Icon(Icons.search_rounded),
              trailing: [
                if (_searchController.text.isNotEmpty)
                  IconButton(
                    tooltip: l10n.adminClearFilters,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {});
                    },
                  ),
              ],
              onChanged: (_) => setState(() {}),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _filterChip(UserFilter.all, l10n.adminFilterAll, null),
                _filterChip(UserFilter.pending, l10n.adminFilterPending,
                    UserAccessStatus.pending),
                _filterChip(UserFilter.expiring, l10n.adminFilterExpiring,
                    UserAccessStatus.active, expiringSoon: true),
                _filterChip(UserFilter.active, l10n.adminFilterActive,
                    UserAccessStatus.active),
                _filterChip(UserFilter.expired, l10n.adminFilterExpired,
                    UserAccessStatus.expired),
                _filterChip(UserFilter.revoked, l10n.adminFilterRevoked,
                    UserAccessStatus.revoked),
              ],
            ),
          ),
          if (!_loading &&
              pending > 0 &&
              _filter != UserFilter.pending &&
              _searchController.text.isEmpty)
            _pendingBanner(pending, l10n, theme),
          Expanded(child: _body(l10n, theme)),
        ],
      ),
    );
  }

  PopupMenuItem<UserSort> _sortItem(UserSort value, String label) =>
      CheckedPopupMenuItem(
        value: value,
        checked: _sort == value,
        child: Text(label),
      );

  Widget _filterChip(
    UserFilter f,
    String label,
    UserAccessStatus? status, {
    bool expiringSoon = false,
  }) {
    final count = f == UserFilter.all
        ? _all.where((s) => !s.isAdmin).length
        : _count(f);
    final selected = _filter == f;
    final color = status == null
        ? null
        : accessStatusColor(context, status, expiringSoon: expiringSoon);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        selected: selected,
        showCheckmark: false,
        avatar: status == null
            ? null
            : Icon(
                accessStatusIcon(status, expiringSoon: expiringSoon),
                size: 18,
                color: color,
              ),
        label: Text(_loading ? label : '$label  $count'),
        onSelected: (_) => _setFilter(f),
      ),
    );
  }

  Widget _pendingBanner(int count, AppLocalizations l10n, ThemeData theme) {
    final color = accessStatusColor(context, UserAccessStatus.pending);
    final isDark = theme.brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Material(
        color: color.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _setFilter(UserFilter.pending),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
            child: Row(
              children: [
                Icon(Icons.how_to_reg_rounded, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.adminPendingBanner(count),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _setFilter(UserFilter.pending),
                  style: TextButton.styleFrom(foregroundColor: color),
                  child: Text(l10n.adminReview),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(AppLocalizations l10n, ThemeData theme) {
    if (_loading) return const _SkeletonList();

    if (_failed) {
      return _Message(
        icon: Icons.cloud_off_rounded,
        text: l10n.adminLoadUsersError,
        action: FilledButton.tonalIcon(
          onPressed: _load,
          icon: const Icon(Icons.refresh_rounded),
          label: Text(l10n.retry),
        ),
      );
    }

    final students = _visible;
    if (students.isEmpty) {
      final searching = _searchController.text.trim().isNotEmpty;
      final filtered = searching || _filter != UserFilter.all;
      return RefreshIndicator(
        onRefresh: () => _load(quiet: true),
        child: _Message(
          scrollable: true,
          icon: searching ? Icons.search_off_rounded : Icons.inbox_outlined,
          text: searching ? l10n.adminNoUsersFound : l10n.adminNoStudentsInFilter,
          action: filtered
              ? TextButton(
                  onPressed: () {
                    _searchController.clear();
                    _setFilter(UserFilter.all);
                  },
                  child: Text(l10n.adminClearFilters),
                )
              : null,
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(quiet: true),
      child: ListView.separated(
        padding: const EdgeInsets.only(top: 4, bottom: 24),
        itemCount: students.length,
        separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
        itemBuilder: (_, i) => _StudentRow(
          student: students[i],
          onTap: () => _open(students[i]),
          onGrant: () => _grant(students[i]),
        ),
      ),
    );
  }
}

/// One student: who, how to reach them, where their access stands, and the
/// single action that row most likely needs.
class _StudentRow extends StatelessWidget {
  const _StudentRow({
    required this.student,
    required this.onTap,
    required this.onGrant,
  });

  final StudentRecord student;
  final VoidCallback onTap;
  final VoidCallback onGrant;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final s = student;
    final status = s.status;
    final color = accessStatusColor(
      context,
      status,
      expiringSoon: s.isExpiringSoon,
    );
    final isDark = theme.brightness == Brightness.dark;

    Widget? action;
    if (!s.isAdmin) {
      if (status == UserAccessStatus.pending) {
        action = FilledButton(onPressed: onGrant, child: Text(l10n.adminApprove));
      } else if (status == UserAccessStatus.expired ||
          status == UserAccessStatus.revoked ||
          s.isExpiringSoon) {
        action = OutlinedButton(onPressed: onGrant, child: Text(l10n.adminRenew));
      }
    }

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: color.withValues(alpha: isDark ? 0.24 : 0.14),
              child: Text(
                s.initials,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          s.displayName(l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (s.isAdmin) ...[
                        const SizedBox(width: 8),
                        _Tag(
                          text: 'ADMIN',
                          color: theme.colorScheme.primary,
                        ),
                      ],
                    ],
                  ),
                  if (s.phone.isNotEmpty)
                    Text(
                      s.phone,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        accessStatusIcon(status, expiringSoon: s.isExpiringSoon),
                        size: 14,
                        color: color,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          s.isAdmin ? l10n.adminVerified : accessSummary(s, l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: color,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (s.hasSharingAttempts) ...[
                        const SizedBox(width: 8),
                        Tooltip(
                          message: l10n.adminDeviceSharingHint,
                          child: Icon(
                            Icons.phonelink_lock_rounded,
                            size: 16,
                            color: theme.colorScheme.error,
                            semanticLabel: l10n.adminDeviceSharingHint,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            action ??
                Icon(
                  Icons.chevron_right_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Placeholder rows shaped like the real list while it loads.
class _SkeletonList extends StatelessWidget {
  const _SkeletonList();

  @override
  Widget build(BuildContext context) {
    final fill = Theme.of(context).colorScheme.surfaceContainerHighest;
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(4),
      ),
    );
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4),
      itemCount: 8,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
      itemBuilder: (_, i) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(
          children: [
            CircleAvatar(radius: 20, backgroundColor: fill),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(140.0 + (i % 3) * 30, 14),
                const SizedBox(height: 8),
                bar(100, 12),
                const SizedBox(height: 6),
                bar(80, 10),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.text,
    this.action,
    this.scrollable = false,
  });

  final IconData icon;
  final String text;
  final Widget? action;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 16),
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
    // Scrollable so pull-to-refresh still works on an empty list.
    return scrollable
        ? ListView(children: [content])
        : Center(child: content);
  }
}
