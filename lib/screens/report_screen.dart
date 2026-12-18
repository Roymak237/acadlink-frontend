import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/api_client.dart';
import '../widgets/common.dart';

const reportTypes = ['Inappropriate content', 'Harassment', 'Spam', 'Copyright', 'Technical issue', 'Other'];

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _mineKey = GlobalKey<AsyncListState<Report>>();

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(tabs: [Tab(text: 'Submit'), Tab(text: 'My reports')]),
          Expanded(
            child: TabBarView(
              children: [
                _ReportForm(onSubmitted: () => _mineKey.currentState?.reload()),
                AsyncList<Report>(
                  key: _mineKey,
                  load: context.read<ApiClient>().myReports,
                  emptyText: "You haven't submitted any reports yet.",
                  itemBuilder: (context, report, reload) => _ReportCard(report: report),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report});

  final Report report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(report.type, style: theme.textTheme.titleMedium)),
                StatusChip.priority(report.priority),
                const SizedBox(width: 4),
                StatusChip.report(report.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Submitted ${formatDateTime(report.createdAt)}'
              '${report.reportedUser != null ? '  •  About: ${report.reportedUser}' : ''}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Text(report.content),
            if (report.resolutionNote != null) ...[
              const SizedBox(height: 8),
              Text('Admin note: ${report.resolutionNote}', style: const TextStyle(fontStyle: FontStyle.italic)),
            ],
            if (report.handledAt != null) ...[
              const SizedBox(height: 4),
              Text('Updated ${formatDateTime(report.handledAt!)}', style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReportForm extends StatefulWidget {
  const _ReportForm({required this.onSubmitted});

  final VoidCallback onSubmitted;

  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  final _formKey = GlobalKey<FormState>();
  final _reportedUser = TextEditingController();
  final _content = TextEditingController();
  String _type = reportTypes.first;
  Priority _priority = Priority.medium;
  bool _busy = false;

  @override
  void dispose() {
    _reportedUser.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final api = context.read<ApiClient>();
    final ok = await runGuarded(
      context,
      () => api.createReport(
        type: _type,
        reportedUser: _reportedUser.text.trim(),
        content: _content.text.trim(),
        priority: _priority,
      ),
      success: 'Report sent. An admin will review it.',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      _formKey.currentState!.reset();
      _reportedUser.clear();
      _content.clear();
      setState(() {
        _type = reportTypes.first;
        _priority = Priority.medium;
      });
      widget.onSubmitted();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Constrained(
        maxWidth: 600,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Report a problem', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  const Text('Tell the admins about abuse, inappropriate content, or something that is broken.'),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _type,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: [for (final t in reportTypes) DropdownMenuItem(value: t, child: Text(t))],
                    onChanged: (v) => setState(() => _type = v ?? reportTypes.first),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _reportedUser,
                    maxLength: 255,
                    decoration: const InputDecoration(
                      labelText: 'User involved (optional)',
                      hintText: 'Name or email',
                    ),
                  ),
                  SegmentedButton<Priority>(
                    segments: const [
                      ButtonSegment(value: Priority.low, label: Text('Low')),
                      ButtonSegment(value: Priority.medium, label: Text('Medium')),
                      ButtonSegment(value: Priority.high, label: Text('High')),
                    ],
                    selected: {_priority},
                    onSelectionChanged: (s) => setState(() => _priority = s.first),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _content,
                    minLines: 4,
                    maxLines: 10,
                    maxLength: 5000,
                    decoration: const InputDecoration(labelText: 'What happened?', alignLabelWithHint: true),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Describe the problem' : null,
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: _busy ? null : _submit,
                    icon: const Icon(Icons.send),
                    label: const Text('Send report'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
