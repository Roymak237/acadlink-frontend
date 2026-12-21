import 'dart:async';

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

/// Loads data with [loadPage] (lazy paging) or [load] (simple list) and shows
/// loading, error (with retry), empty, list + Load more, and pull-to-refresh.
class AsyncList<T> extends StatefulWidget {
  const AsyncList({
    super.key,
    this.loadPage,
    this.load,
    required this.itemBuilder,
    required this.emptyText,
    this.header,
  }) : assert(loadPage != null || load != null);

  final Future<PageResult<T>> Function(int page)? loadPage;
  final Future<List<T>> Function()? load;
  final Widget Function(BuildContext context, T item, VoidCallback reload) itemBuilder;
  final String emptyText;
  final Widget? header;

  @override
  State<AsyncList<T>> createState() => AsyncListState<T>();
}

class AsyncListState<T> extends State<AsyncList<T>> {
  final List<T> _items = [];
  bool _loading = true;
  Object? _error;
  bool _hasMore = false;
  int _page = 1;
  bool _loadingMore = false;
  Object? _loadMoreError;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadFirst(initial: true));
  }

  Future<PageResult<T>> _fetchPage(int page) async {
    final pageLoader = widget.loadPage;
    if (pageLoader != null) return pageLoader(page);
    final items = await widget.load!();
    return PageResult(
      items: items,
      total: items.length,
      page: 1,
      pageSize: items.length,
      pages: items.isEmpty ? 0 : 1,
    );
  }

  Future<void> _loadFirst({bool initial = false}) async {
    final generation = ++_generation;
    if (!initial) {
      setState(() {
        _loading = true;
        _error = null;
        _loadingMore = false;
        _loadMoreError = null;
      });
    }
    try {
      final result = await _fetchPage(1);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items
          ..clear()
          ..addAll(result.items);
        _page = 1;
        _hasMore = result.hasMore;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void reload() {
    unawaited(_loadFirst());
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    final generation = _generation;
    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
    });
    try {
      final result = await _fetchPage(_page + 1);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items.addAll(result.items);
        _page += 1;
        _hasMore = result.hasMore;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loadMoreError = error;
        _loadingMore = false;
      });
    }
  }

  Widget _loadMoreTile() {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }
    if (_loadMoreError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            Text(errorText(_loadMoreError!), textAlign: TextAlign.center),
            TextButton(onPressed: _loadMore, child: const Text('Try again')),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(child: OutlinedButton(onPressed: _loadMore, child: const Text('Load more'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[if (widget.header != null) widget.header!];
    if (_loading) {
      children.add(const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      ));
    } else if (_error != null) {
      children.add(_Message(
        icon: Icons.cloud_off,
        text: errorText(_error!),
        action: TextButton(onPressed: reload, child: const Text('Try again')),
      ));
    } else if (_items.isEmpty) {
      children.add(_Message(icon: Icons.inbox_outlined, text: widget.emptyText));
    } else {
      children.addAll(_items.map((item) => widget.itemBuilder(context, item, reload)));
      if (_hasMore || _loadingMore || _loadMoreError != null) {
        children.add(_loadMoreTile());
      }
    }
    return RefreshIndicator(
      onRefresh: () => _loadFirst(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: children,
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
