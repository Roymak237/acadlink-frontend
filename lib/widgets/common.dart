import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../services/api_client.dart';

final _dateTime = DateFormat('d MMM yyyy, HH:mm');
final _date = DateFormat('d MMM yyyy');

String formatDateTime(DateTime value) => _dateTime.format(value);

String formatDate(DateTime value) => _date.format(value);

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String errorText(Object error) => error is ApiException ? error.message : 'Something went wrong: $error';

void showSnack(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? Theme.of(context).colorScheme.error : null,
    ));
}

/// Runs [action] and shows any error as a snackbar. Returns true on success.
Future<bool> runGuarded(BuildContext context, Future<void> Function() action, {String? success}) async {
  try {
    await action();
    if (success != null && context.mounted) showSnack(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showSnack(context, errorText(e), error: true);
    return false;
  }
}

Future<bool> confirm(BuildContext context, String title, String message, {String action = 'Delete'}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
      ],
    ),
  );
  return result ?? false;
}

/// Asks for optional free text (e.g. a rejection reason). Returns null if cancelled.
Future<String?> askText(BuildContext context, {required String title, required String label, required String action}) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLines: 3,
        maxLength: 500,
        decoration: InputDecoration(labelText: label),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: Text(action)),
      ],
    ),
  ).whenComplete(controller.dispose);
}

/// Loads data with [load] and shows loading, error (with retry), empty, or the data.
class AsyncList<T> extends StatefulWidget {
  const AsyncList({
    super.key,
    required this.load,
    required this.itemBuilder,
    required this.emptyText,
    this.header,
  });

  final Future<List<T>> Function() load;
  final Widget Function(BuildContext context, T item, VoidCallback reload) itemBuilder;
  final String emptyText;
  final Widget? header;

  @override
  State<AsyncList<T>> createState() => AsyncListState<T>();
}

class AsyncListState<T> extends State<AsyncList<T>> {
  late Future<List<T>> _future = widget.load();

  void reload() {
    setState(() {
      _future = widget.load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        reload();
        await _future.then((_) {}, onError: (_) {});
      },
      child: FutureBuilder<List<T>>(
        future: _future,
        builder: (context, snapshot) {
          final children = <Widget>[if (widget.header != null) widget.header!];
          if (snapshot.connectionState != ConnectionState.done) {
            children.add(const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ));
          } else if (snapshot.hasError) {
            children.add(_Message(
              icon: Icons.cloud_off,
              text: errorText(snapshot.error!),
              action: TextButton(onPressed: reload, child: const Text('Try again')),
            ));
          } else if (snapshot.data!.isEmpty) {
            children.add(_Message(icon: Icons.inbox_outlined, text: widget.emptyText));
          } else {
            children.addAll(snapshot.data!.map((item) => widget.itemBuilder(context, item, reload)));
          }
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: children,
          );
        },
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
          ?action,
        ],
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, this.color, {super.key});

  factory StatusChip.moderation(ModerationStatus status) => switch (status) {
        ModerationStatus.pending => const StatusChip('Pending', Colors.orange),
        ModerationStatus.approved => const StatusChip('Approved', Colors.green),
        ModerationStatus.rejected => const StatusChip('Rejected', Colors.red),
      };

  factory StatusChip.priority(Priority priority) => switch (priority) {
        Priority.low => const StatusChip('Low', Colors.blueGrey),
        Priority.medium => const StatusChip('Medium', Colors.blue),
        Priority.high => const StatusChip('High', Colors.red),
      };

  factory StatusChip.report(ReportStatus status) => switch (status) {
        ReportStatus.underReview => const StatusChip('Under review', Colors.orange),
        ReportStatus.resolved => const StatusChip('Resolved', Colors.green),
        ReportStatus.escalated => const StatusChip('Escalated', Colors.red),
      };

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// Centers content and caps its width so forms look right on wide screens.
class Constrained extends StatelessWidget {
  const Constrained({super.key, required this.child, this.maxWidth = 720});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
    );
  }
}

Color parseHexColor(String hex) {
  final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
  return value == null ? Colors.blue : Color(0xFF000000 | value);
}
