import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/api_client.dart';
import '../services/auth_state.dart';
import '../widgets/common.dart';
import 'notes_screen.dart' show openNote;

class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 5,
      child: Column(children: [
        TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(icon: Icon(Icons.dashboard_outlined), text: 'Overview'),
            Tab(icon: Icon(Icons.description_outlined), text: 'Notes'),
            Tab(icon: Icon(Icons.campaign_outlined), text: 'Announcements'),
            Tab(icon: Icon(Icons.flag_outlined), text: 'Reports'),
            Tab(icon: Icon(Icons.people_outline), text: 'Users'),
          ],
        ),
        Expanded(
          child: TabBarView(children: [
            _Overview(),
            _NotesQueue(),
            _AnnouncementsQueue(),
            _Reports(),
            _Users(),
          ]),
        ),
      ]),
    );
  }
}

// ---------------- Overview ----------------

class _Overview extends StatefulWidget {
  const _Overview();

  @override
  State<_Overview> createState() => _OverviewState();
}

class _OverviewState extends State<_Overview> {
  late Future<AdminStats> _future = context.read<ApiClient>().adminStats();

  void _reload() {
    final future = context.read<ApiClient>().adminStats();
    setState(() {
      _future = future;
    });
  }

  void _go(int tab) => DefaultTabController.of(context).animateTo(tab);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final me = context.watch<AuthState>().user;
    return RefreshIndicator(
      onRefresh: () async {
        _reload();
        await _future.then((_) {}, onError: (_) {});
      },
      child: FutureBuilder<AdminStats>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ListView(children: [
              const SizedBox(height: 48),
              Center(child: Text(errorText(snapshot.error!))),
              Center(child: TextButton(onPressed: _reload, child: const Text('Try again'))),
            ]);
          }
          final stats = snapshot.data!;
          final pendingTotal = stats.pendingNotes + stats.pendingAnnouncements;
          return ListView(
            padding: const EdgeInsets.all(16),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              _DashboardHeader(name: me?.name ?? 'Admin', pending: pendingTotal),
              const SizedBox(height: 20),
              Text('At a glance', style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              Wrap(spacing: 12, runSpacing: 12, children: [
                _StatCard(
                  label: 'Pending notes',
                  value: stats.pendingNotes,
                  icon: Icons.description,
                  color: Colors.orange,
                  onTap: () => _go(1),
                ),
                _StatCard(
                  label: 'Pending announcements',
                  value: stats.pendingAnnouncements,
                  icon: Icons.campaign,
                  color: Colors.purple,
                  onTap: () => _go(2),
                ),
                _StatCard(
                  label: 'Open reports',
                  value: stats.activeReports,
                  icon: Icons.flag,
                  color: Colors.red,
                  onTap: () => _go(3),
                ),
                _StatCard(
                  label: 'Total users',
                  value: stats.totalUsers,
                  icon: Icons.people,
                  color: Colors.blue,
                  onTap: () => _go(4),
                ),
              ]),
              const SizedBox(height: 24),
              Row(children: [
                Text('Recent activity', style: theme.textTheme.titleMedium),
                const Spacer(),
                TextButton.icon(
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Refresh'),
                ),
              ]),
              const SizedBox(height: 8),
              if (stats.recentActivity.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: Text('Nothing yet.')),
                )
              else
                Card(
                  child: Column(
                    children: [
                      for (var i = 0; i < stats.recentActivity.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        _ActivityTile(item: stats.recentActivity[i]),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({required this.name, required this.pending});

  final String name;
  final int pending;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [theme.colorScheme.primary, theme.colorScheme.primaryContainer],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: theme.colorScheme.onPrimary,
            child: Text(
              _initials(name),
              style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome back, $name',
                  style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.onPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  formatDate(DateTime.now()),
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onPrimary),
                ),
              ],
            ),
          ),
          if (pending > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.onPrimary.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.pending_actions, size: 18, color: theme.colorScheme.onPrimary),
                const SizedBox(width: 6),
                Text(
                  '$pending pending',
                  style: TextStyle(color: theme.colorScheme.onPrimary, fontWeight: FontWeight.w600),
                ),
              ]),
            ),
        ],
      ),
    );
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.item});

  final ActivityItem item;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (item.kind) {
      'note' => (Icons.description, Colors.orange),
      'announcement' => (Icons.campaign, Colors.purple),
      _ => (Icons.flag, Colors.red),
    };
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.15),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('${item.kind}  •  ${item.status.replaceAll('_', ' ')}  •  ${formatDateTime(item.createdAt)}'),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.onTap,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 200,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$value', style: theme.textTheme.headlineSmall),
                  Text(label, style: theme.textTheme.bodySmall),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ---------------- Moderation queues ----------------

Widget _moderationActions(
  BuildContext context, {
  required Future<void> Function() approve,
  required Future<void> Function(String? reason) reject,
  required VoidCallback onDone,
  bool canApprove = true,
  bool canReject = true,
}) {
  return Row(mainAxisSize: MainAxisSize.min, children: [
    if (canApprove)
      IconButton(
        tooltip: 'Approve',
        color: Colors.green,
        icon: const Icon(Icons.check_circle),
        onPressed: () async {
          if (await runGuarded(context, approve, success: 'Approved')) onDone();
        },
      ),
    if (canReject)
      IconButton(
        tooltip: 'Reject',
        color: Colors.red,
        icon: const Icon(Icons.cancel),
        onPressed: () async {
          final reason = await askText(context, title: 'Reject', label: 'Reason (optional)', action: 'Reject');
          if (reason == null || !context.mounted) return;
          if (await runGuarded(context, () => reject(reason.isEmpty ? null : reason), success: 'Rejected')) onDone();
        },
      ),
  ]);
}

class _StatusFilter extends StatelessWidget {
  const _StatusFilter({required this.selected, required this.onSelected});

  final ModerationStatus selected;
  final ValueChanged<ModerationStatus> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final status in ModerationStatus.values)
            ChoiceChip(
              label: Text(switch (status) {
                ModerationStatus.pending => 'Pending',
                ModerationStatus.approved => 'Approved',
                ModerationStatus.rejected => 'Rejected',
              }),
              selected: selected == status,
              onSelected: (_) => onSelected(status),
            ),
        ],
      ),
    );
  }
}

class _NotesQueue extends StatefulWidget {
  const _NotesQueue();

  @override
  State<_NotesQueue> createState() => _NotesQueueState();
}

class _NotesQueueState extends State<_NotesQueue> {
  final _listKey = GlobalKey<AsyncListState<Note>>();
  ModerationStatus _filter = ModerationStatus.pending;

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    return AsyncList<Note>(
      key: _listKey,
      loadPage: (page) => api.noteQueue(status: _filter, page: page),
      emptyText: switch (_filter) {
        ModerationStatus.pending => 'No notes waiting for review.',
        ModerationStatus.approved => 'No approved notes yet.',
        ModerationStatus.rejected => 'No rejected notes.',
      },
      header: _StatusFilter(
        selected: _filter,
        onSelected: (status) {
          setState(() => _filter = status);
          _listKey.currentState?.reload();
        },
      ),
      itemBuilder: (context, note, reload) => Card(
        child: ListTile(
          leading: IconButton(
            tooltip: 'Open file',
            icon: const Icon(Icons.open_in_new),
            onPressed: () => openNote(context, note),
          ),
          title: Text(note.title),
          subtitle: Text(
            '${note.course}  •  ${note.uploaderName}  •  ${note.fileName} (${formatBytes(note.fileSize)})'
            '${note.description != null ? '\n${note.description}' : ''}'
            '${note.rejectionReason != null ? '\nReason: ${note.rejectionReason}' : ''}',
          ),
          trailing: _moderationActions(
            context,
            approve: () => api.approveNote(note.id),
            reject: (reason) => api.rejectNote(note.id, reason),
            canApprove: note.status != ModerationStatus.approved,
            canReject: note.status != ModerationStatus.rejected,
            onDone: reload,
          ),
        ),
      ),
    );
  }
}

class _AnnouncementsQueue extends StatefulWidget {
  const _AnnouncementsQueue();

  @override
  State<_AnnouncementsQueue> createState() => _AnnouncementsQueueState();
}

class _AnnouncementsQueueState extends State<_AnnouncementsQueue> {
  final _listKey = GlobalKey<AsyncListState<Announcement>>();
  ModerationStatus _filter = ModerationStatus.pending;

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    return AsyncList<Announcement>(
      key: _listKey,
      loadPage: (page) => api.announcementQueue(status: _filter, page: page),
      emptyText: switch (_filter) {
        ModerationStatus.pending => 'No announcements waiting for review.',
        ModerationStatus.approved => 'No approved announcements yet.',
        ModerationStatus.rejected => 'No rejected announcements.',
      },
      header: _StatusFilter(
        selected: _filter,
        onSelected: (status) {
          setState(() => _filter = status);
          _listKey.currentState?.reload();
        },
      ),
      itemBuilder: (context, item, reload) => Card(
        child: ListTile(
          title: Row(children: [
            Expanded(child: Text(item.title)),
            StatusChip.priority(item.priority),
          ]),
          subtitle: Text(
            '${item.course}  •  ${item.authorName}\n${item.content}'
            '${item.rejectionReason != null ? '\nReason: ${item.rejectionReason}' : ''}',
          ),
          isThreeLine: true,
          trailing: _moderationActions(
            context,
            approve: () => api.approveAnnouncement(item.id),
            reject: (reason) => api.rejectAnnouncement(item.id, reason),
            canApprove: item.status != ModerationStatus.approved,
            canReject: item.status != ModerationStatus.rejected,
            onDone: reload,
          ),
        ),
      ),
    );
  }
}

// ---------------- Reports ----------------

class _Reports extends StatefulWidget {
  const _Reports();

  @override
  State<_Reports> createState() => _ReportsState();
}

class _ReportsState extends State<_Reports> {
  final _listKey = GlobalKey<AsyncListState<Report>>();
  ReportStatus? _filter = ReportStatus.underReview;

  Future<void> _act(Report report, bool resolve, VoidCallback reload) async {
    final note = await askText(
      context,
      title: resolve ? 'Resolve report' : 'Escalate report',
      label: 'Note (optional)',
      action: resolve ? 'Resolve' : 'Escalate',
    );
    if (note == null || !mounted) return;
    final api = context.read<ApiClient>();
    final value = note.isEmpty ? null : note;
    if (await runGuarded(
      context,
      () => resolve ? api.resolveReport(report.id, value) : api.escalateReport(report.id, value),
      success: resolve ? 'Report resolved' : 'Report escalated',
    )) {
      reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    return AsyncList<Report>(
      key: _listKey,
      load: () => api.reports(status: _filter),
      emptyText: 'No reports here.',
      header: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Wrap(spacing: 8, children: [
          for (final option in <ReportStatus?>[null, ...ReportStatus.values])
            ChoiceChip(
              label: Text(option?.label ?? 'All'),
              selected: _filter == option,
              onSelected: (_) {
                setState(() => _filter = option);
                _listKey.currentState?.reload();
              },
            ),
        ]),
      ),
      itemBuilder: (context, report, reload) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(report.type, style: Theme.of(context).textTheme.titleMedium)),
              StatusChip.priority(report.priority),
              const SizedBox(width: 4),
              StatusChip.report(report.status),
            ]),
            Text(
              'From ${report.reporterName}  •  ${formatDateTime(report.createdAt)}'
              '${report.reportedUser != null ? '  •  About: ${report.reportedUser}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            SelectableText(report.content),
            if (report.resolutionNote != null) ...[
              const SizedBox(height: 8),
              Text('Admin note: ${report.resolutionNote}', style: const TextStyle(fontStyle: FontStyle.italic)),
            ],
            if (report.status != ReportStatus.resolved)
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(spacing: 8, children: [
                  if (report.status != ReportStatus.escalated)
                    OutlinedButton(onPressed: () => _act(report, false, reload), child: const Text('Escalate')),
                  FilledButton(onPressed: () => _act(report, true, reload), child: const Text('Resolve')),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}

// ---------------- Users ----------------

class _Users extends StatefulWidget {
  const _Users();

  @override
  State<_Users> createState() => _UsersState();
}

class _UsersState extends State<_Users> {
  final _listKey = GlobalKey<AsyncListState<User>>();
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _toggleRole(User user, VoidCallback reload) async {
    final makeAdmin = !user.isAdmin;
    final ok = await confirm(
      context,
      makeAdmin ? 'Make admin?' : 'Remove admin?',
      makeAdmin
          ? '${user.name} will be able to moderate content and manage users.'
          : '${user.name} will become a regular student.',
      action: makeAdmin ? 'Make admin' : 'Remove admin',
    );
    if (!ok || !mounted) return;
    final api = context.read<ApiClient>();
    if (await runGuarded(context, () => api.setRole(user.id, makeAdmin ? Role.admin : Role.student),
        success: 'Role updated')) {
      reload();
    }
  }

  Future<void> _toggleActive(User user, VoidCallback reload) async {
    final suspend = user.isActive;
    final ok = await confirm(
      context,
      suspend ? 'Suspend user?' : 'Reactivate user?',
      suspend
          ? "${user.name} will be signed out and won't be able to log in until reactivated."
          : '${user.name} will be able to sign in again.',
      action: suspend ? 'Suspend' : 'Reactivate',
    );
    if (!ok || !mounted) return;
    final api = context.read<ApiClient>();
    if (await runGuarded(
      context,
      () => api.setUserActive(user.id, !suspend),
      success: suspend ? 'User suspended' : 'User reactivated',
    )) {
      reload();
    }
  }

  Future<void> _deleteUser(User user, VoidCallback reload) async {
    final ok = await confirm(
      context,
      'Delete user?',
      '${user.name} and their notes, announcements, reports and timetable will be permanently removed.',
      action: 'Delete user',
    );
    if (!ok || !mounted) return;
    final api = context.read<ApiClient>();
    if (await runGuarded(context, () => api.deleteUser(user.id), success: 'User deleted')) reload();
  }

  Future<void> _onAction(User user, String action, VoidCallback reload) async {
    switch (action) {
      case 'role':
        await _toggleRole(user, reload);
        break;
      case 'status':
        await _toggleActive(user, reload);
        break;
      case 'delete':
        await _deleteUser(user, reload);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    final me = context.watch<AuthState>().user;
    return AsyncList<User>(
      key: _listKey,
      loadPage: (page) => api.users(query: _search.text.trim(), page: page),
      emptyText: 'No users match.',
      header: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextField(
          controller: _search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Search by name or email',
            isDense: true,
            suffixIcon: IconButton(
              tooltip: 'Search',
              icon: const Icon(Icons.arrow_forward),
              onPressed: () => _listKey.currentState?.reload(),
            ),
          ),
          onSubmitted: (_) => _listKey.currentState?.reload(),
        ),
      ),
      itemBuilder: (context, user, reload) => Card(
        child: ListTile(
          leading: Icon(user.isAdmin ? Icons.admin_panel_settings : Icons.person),
          title: Row(children: [
            Flexible(child: Text(user.name, overflow: TextOverflow.ellipsis)),
            if (!user.isActive) ...[
              const SizedBox(width: 8),
              const StatusChip('Suspended', Colors.red),
            ],
          ]),
          subtitle: Text(user.email),
          trailing: user.id == me?.id
              ? const StatusChip('You', Colors.blue)
              : PopupMenuButton<String>(
                  tooltip: 'User actions',
                  onSelected: (action) => _onAction(user, action, reload),
                  itemBuilder: (context) => [
                    PopupMenuItem(value: 'role', child: Text(user.isAdmin ? 'Remove admin' : 'Make admin')),
                    PopupMenuItem(value: 'status', child: Text(user.isActive ? 'Suspend' : 'Reactivate')),
                    const PopupMenuItem(value: 'delete', child: Text('Delete user')),
                  ],
                ),
        ),
      ),
    );
  }
}
