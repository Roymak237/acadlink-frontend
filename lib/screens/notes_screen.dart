import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../services/api_client.dart';
import '../services/auth_state.dart';
import '../widgets/common.dart';

/// Must match ALLOWED_TYPES in backend/app/routers/notes.py.
const allowedNoteExtensions = ['pdf', 'doc', 'docx', 'ppt', 'pptx', 'xls', 'xlsx', 'txt', 'md', 'png', 'jpg', 'jpeg'];

Future<void> openNote(BuildContext context, Note note) async {
  final api = context.read<ApiClient>();
  await runGuarded(context, () async {
    final url = await api.noteDownloadUrl(note.id);
    final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!opened) throw ApiException("Couldn't open the file on this device.");
  });
}

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _browseKey = GlobalKey<AsyncListState<Note>>();
  final _mineKey = GlobalKey<AsyncListState<Note>>();
  final _search = TextEditingController();
  final _course = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    _course.dispose();
    super.dispose();
  }

  void _applyFilters() => _browseKey.currentState?.reload();

  Future<void> _upload() async {
    final uploaded = await showDialog<Note>(context: context, builder: (_) => const _UploadDialog());
    if (uploaded == null || !mounted) return;
    showSnack(
      context,
      uploaded.status == ModerationStatus.approved
          ? 'Note published'
          : 'Note uploaded. It will appear for everyone once an admin approves it.',
    );
    _mineKey.currentState?.reload();
    _browseKey.currentState?.reload();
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
          child: Column(
            children: [
              const TabBar(tabs: [Tab(text: 'Browse'), Tab(text: 'My uploads')]),
              Expanded(
                child: TabBarView(
                  children: [
                    AsyncList<Note>(
                      key: _browseKey,
                      loadPage: (page) => api.notes(
                        query: _search.text.trim(),
                        course: _course.text.trim(),
                        page: page,
                      ),
                      emptyText: 'No notes found. Try a different search, or upload the first one.',
                      header: _filters(),
                      itemBuilder: (context, note, reload) => _NoteTile(
                        note: note,
                        canDelete: me != null && (me.isAdmin || me.id == note.uploaderId),
                        onChanged: reload,
                      ),
                    ),
                    AsyncList<Note>(
                      key: _mineKey,
                      loadPage: (page) => api.myNotes(page: page),
                      emptyText: "You haven't uploaded any notes yet.",
                      itemBuilder: (context, note, reload) => _NoteTile(
                        note: note,
                        canDelete: true,
                        canEdit: note.status == ModerationStatus.pending,
                        showStatus: true,
                        onChanged: reload,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _upload,
          icon: const Icon(Icons.upload_file),
          label: const Text('Upload'),
        ),
      ),
    );
  }

  Widget _filters() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 320,
            child: TextField(
              controller: _search,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search title or description',
                isDense: true,
              ),
              onSubmitted: (_) => _applyFilters(),
            ),
          ),
          SizedBox(
            width: 160,
            child: TextField(
              controller: _course,
              decoration: const InputDecoration(hintText: 'Course code', isDense: true),
              textCapitalization: TextCapitalization.characters,
              onSubmitted: (_) => _applyFilters(),
            ),
          ),
          FilledButton.tonal(onPressed: _applyFilters, child: const Text('Search')),
          TextButton(
            onPressed: () {
              _search.clear();
              _course.clear();
              _applyFilters();
            },
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }
}

class _NoteTile extends StatelessWidget {
  const _NoteTile({
    required this.note,
    required this.canDelete,
    required this.onChanged,
    this.canEdit = false,
    this.showStatus = false,
  });

  final Note note;
  final bool canDelete;
  final bool canEdit;
  final bool showStatus;
  final VoidCallback onChanged;

  Future<void> _delete(BuildContext context) async {
    final api = context.read<ApiClient>();
    if (!await confirm(context, 'Delete note?', '"${note.title}" will be removed for everyone.')) return;
    if (!context.mounted) return;
    if (await runGuarded(context, () => api.deleteNote(note.id), success: 'Note deleted')) onChanged();
  }

  Future<void> _edit(BuildContext context) async {
    final updated = await showDialog<Note>(context: context, builder: (_) => _EditNoteDialog(note: note));
    if (updated == null || !context.mounted) return;
    showSnack(context, 'Note updated. It stays pending until an admin approves it.');
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.description),
        title: Text(note.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${note.course}  •  ${note.uploaderName}  •  ${formatDateTime(note.createdAt)}'),
            Text('${note.fileName} (${formatBytes(note.fileSize)})'),
            if (note.description != null) Text(note.description!, maxLines: 2, overflow: TextOverflow.ellipsis),
            if (showStatus) ...[
              const SizedBox(height: 4),
              StatusChip.moderation(note.status),
              if (note.rejectionReason != null) Text('Reason: ${note.rejectionReason}'),
            ],
          ],
        ),
        isThreeLine: true,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(tooltip: 'Open', icon: const Icon(Icons.download), onPressed: () => openNote(context, note)),
            if (canEdit)
              IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(context)),
            if (canDelete)
              IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(context)),
          ],
        ),
      ),
    );
  }
}

class _EditNoteDialog extends StatefulWidget {
  const _EditNoteDialog({required this.note});

  final Note note;

  @override
  State<_EditNoteDialog> createState() => _EditNoteDialogState();
}

class _EditNoteDialogState extends State<_EditNoteDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _course;
  late final TextEditingController _description;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.note.title);
    _course = TextEditingController(text: widget.note.course);
    _description = TextEditingController(text: widget.note.description ?? '');
  }

  @override
  void dispose() {
    _title.dispose();
    _course.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final description = _description.text.trim();
      final updated = await context.read<ApiClient>().updateNote(
            widget.note.id,
            title: _title.text.trim(),
            course: _course.text.trim(),
            description: description.isEmpty ? null : description,
          );
      if (mounted) Navigator.pop(context, updated);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit note'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'File: ${widget.note.fileName} (${formatBytes(widget.note.fileSize)}). '
                  'To change the file, delete this note and upload a new one.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _title,
                  autofocus: true,
                  maxLength: 200,
                  decoration: const InputDecoration(labelText: 'Title'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a title' : null,
                ),
                TextFormField(
                  controller: _course,
                  maxLength: 50,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Course code', hintText: 'e.g. CS101'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the course code' : null,
                ),
                TextFormField(
                  controller: _description,
                  maxLines: 3,
                  maxLength: 2000,
                  decoration: const InputDecoration(labelText: 'Description (optional)'),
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
              : const Text('Save'),
        ),
      ],
    );
  }
}

class _UploadDialog extends StatefulWidget {
  const _UploadDialog();

  @override
  State<_UploadDialog> createState() => _UploadDialogState();
}

class _UploadDialogState extends State<_UploadDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _course = TextEditingController();
  final _description = TextEditingController();
  UploadFile? _file;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _course.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: allowedNoteExtensions,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    setState(() {
      _file = UploadFile(name: picked.name, bytes: bytes);
      _error = null;
      if (_title.text.trim().isEmpty) {
        final dot = picked.name.lastIndexOf('.');
        _title.text = dot > 0 ? picked.name.substring(0, dot) : picked.name;
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_file == null) {
      setState(() => _error = 'Choose a file to upload');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final note = await context.read<ApiClient>().uploadNote(
            title: _title.text.trim(),
            course: _course.text.trim(),
            description: _description.text.trim(),
            file: _file!,
          );
      if (mounted) Navigator.pop(context, note);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Upload a note'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pick,
                  icon: const Icon(Icons.attach_file),
                  label: Text(
                    _file == null ? 'Choose file' : '${_file!.name} (${formatBytes(_file!.bytes.length)})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Allowed: ${allowedNoteExtensions.join(', ')}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                TextFormField(
                  controller: _title,
                  maxLength: 200,
                  decoration: const InputDecoration(labelText: 'Title'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a title' : null,
                ),
                TextFormField(
                  controller: _course,
                  maxLength: 50,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Course code', hintText: 'e.g. CS101'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the course code' : null,
                ),
                TextFormField(
                  controller: _description,
                  maxLines: 3,
                  maxLength: 2000,
                  decoration: const InputDecoration(labelText: 'Description (optional)'),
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
              : const Text('Upload'),
        ),
      ],
    );
  }
}
