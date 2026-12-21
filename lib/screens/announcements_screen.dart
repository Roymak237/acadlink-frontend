import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/api_client.dart';
import '../services/auth_state.dart';
import '../widgets/common.dart';

class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key});

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  final _allKey = GlobalKey<AsyncListState<Announcement>>();
  final _mineKey = GlobalKey<AsyncListState<Announcement>>();

  Future<void> _create() async {
    final created = await showDialog<Announcement>(context: context, builder: (_) => const _AnnouncementDialog());
    if (created == null || !mounted) return;
    showSnack(
      context,
      created.status == ModerationStatus.approved
          ? 'Announcement published'
          : 'Announcement submitted. It will be visible once an admin approves it.',
    );
    _allKey.currentState?.reload();
    _mineKey.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<ApiClient>();
    final me = context.watch<AuthState>().user;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        body: Constrained(
          maxWidth: 900,
          child: Column(children: [
            const TabBar(tabs: [Tab(text: 'All'), Tab(text: 'My posts')]),
            Expanded(
              child: TabBarView(children: [
                AsyncList<Announcement>(
                  key: _allKey,
                  loadPage: (page) => api.announcements(page: page),
                  emptyText: 'No announcements yet.',
                  itemBuilder: (context, item, reload) => _AnnouncementCard(
                    item: item,
                    canDelete: me != null && (me.isAdmin || me.id == item.authorId),
                    onChanged: reload,
                  ),
                ),
                AsyncList<Announcement>(
                  key: _mineKey,
                  loadPage: (page) => api.myAnnouncements(page: page),
                  emptyText: "You haven't posted any announcements.",
                  itemBuilder: (context, item, reload) => _AnnouncementCard(
                    item: item,
                    canDelete: true,
                    canEdit: item.status == ModerationStatus.pending,
                    showStatus: true,
                    onChanged: reload,
                  ),
                ),
              ]),
            ),
          ]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _create,
          icon: const Icon(Icons.add),
          label: const Text('Post'),
        ),
      ),
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({
    required this.item,
    required this.canDelete,
    required this.onChanged,
    this.canEdit = false,
    this.showStatus = false,
  });

  final Announcement item;
  final bool canDelete;
  final bool canEdit;
  final bool showStatus;
  final VoidCallback onChanged;

  Future<void> _delete(BuildContext context) async {
    final api = context.read<ApiClient>();
    if (!await confirm(context, 'Delete announcement?', '"${item.title}" will be removed.')) return;
    if (!context.mounted) return;
    if (await runGuarded(context, () => api.deleteAnnouncement(item.id), success: 'Announcement deleted')) onChanged();
  }

  Future<void> _edit(BuildContext context) async {
    final updated = await showDialog<Announcement>(
      context: context,
      builder: (_) => _AnnouncementDialog(existing: item),
    );
    if (updated == null || !context.mounted) return;
    showSnack(context, 'Announcement updated. It stays pending until an admin approves it.');
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(item.title, style: theme.textTheme.titleMedium)),
              StatusChip.priority(item.priority),
              if (showStatus) ...[const SizedBox(width: 4), StatusChip.moderation(item.status)],
              if (canEdit)
                IconButton(
                  tooltip: 'Edit',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _edit(context),
                ),
              if (canDelete)
                IconButton(
                  tooltip: 'Delete',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _delete(context),
                ),
            ]),
            Text(
              '${item.course}  •  ${item.authorName}  •  ${formatDateTime(item.createdAt)}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            SelectableText(item.content),
            if (showStatus && item.rejectionReason != null) ...[
              const SizedBox(height: 8),
              Text('Rejected: ${item.rejectionReason}', style: TextStyle(color: theme.colorScheme.error)),
            ],
          ],
        ),
      ),
    );
  }
}

class _AnnouncementDialog extends StatefulWidget {
  const _AnnouncementDialog({this.existing});

  final Announcement? existing;

  @override
  State<_AnnouncementDialog> createState() => _AnnouncementDialogState();
}

class _AnnouncementDialogState extends State<_AnnouncementDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _course;
  late final TextEditingController _content;
  late Priority _priority;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _title = TextEditingController(text: existing?.title ?? '');
    _course = TextEditingController(text: existing?.course ?? '');
    _content = TextEditingController(text: existing?.content ?? '');
    _priority = existing?.priority ?? Priority.medium;
  }

  @override
  void dispose() {
    _title.dispose();
    _course.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final api = context.read<ApiClient>();
      final title = _title.text.trim();
      final course = _course.text.trim().isEmpty ? 'All Courses' : _course.text.trim();
      final content = _content.text.trim();
      final existing = widget.existing;
      final saved = existing == null
          ? await api.createAnnouncement(
              title: title,
              course: course,
              content: content,
              priority: _priority,
            )
          : await api.updateAnnouncement(
              existing.id,
              title: title,
              course: course,
              content: content,
              priority: _priority,
            );
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return AlertDialog(
      title: Text(editing ? 'Edit announcement' : 'New announcement'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _title,
                  autofocus: true,
                  maxLength: 200,
                  decoration: const InputDecoration(labelText: 'Title'),
                  validator: _required,
                ),
                TextFormField(
                  controller: _course,
                  maxLength: 100,
                  decoration: const InputDecoration(
                    labelText: 'Course (optional)',
                    hintText: 'Leave blank for a general, all-courses post',
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<Priority>(
                  segments: const [
                    ButtonSegment(value: Priority.low, label: Text('Low')),
                    ButtonSegment(value: Priority.medium, label: Text('Medium')),
                    ButtonSegment(value: Priority.high, label: Text('High')),
                  ],
                  selected: {_priority},
                  onSelectionChanged: (s) => setState(() => _priority = s.first),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _content,
                  minLines: 4,
                  maxLines: 10,
                  maxLength: 10000,
                  decoration: const InputDecoration(labelText: 'Message', alignLabelWithHint: true),
                  validator: _required,
                ),
                if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(widget.existing == null ? 'Submit' : 'Save'),
        ),
      ],
    );
  }
}
