import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/api_client.dart';
import '../widgets/common.dart';
import 'event_dialog.dart';

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  late DateTime _weekStart = _mondayOf(DateTime.now());
  List<TimetableEvent>? _events;
  String? _error;

  static DateTime _mondayOf(DateTime day) {
    final date = DateTime(day.year, day.month, day.day);
    return date.subtract(Duration(days: date.weekday - 1));
  }

  ApiClient get _api => context.read<ApiClient>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final events = await _api.events();
      if (mounted) setState(() => _events = events);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _add([DateTime? day]) async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => EventDialog(initialDay: day ?? DateTime.now()),
    );
    if (data == null || !mounted) return;
    if (await runGuarded(context, () => _api.createEvent(data), success: 'Event added')) _load();
  }

  Future<void> _edit(TimetableEvent event) async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => EventDialog(event: event),
    );
    if (data == null || !mounted) return;
    if (await runGuarded(context, () => _api.updateEvent(event.id, data), success: 'Event updated')) _load();
  }

  Future<void> _delete(TimetableEvent event) async {
    final ok = await confirm(
      context,
      'Delete event?',
      event.repeatDays.isEmpty ? '"${event.title}" will be removed.' : '"${event.title}" and all its repeats will be removed.',
    );
    if (!ok || !mounted) return;
    if (await runGuarded(context, () => _api.deleteEvent(event.id), success: 'Event deleted')) _load();
  }

  @override
  Widget build(BuildContext context) {
    final weekEnd = _weekStart.add(const Duration(days: 6));
    final header = Row(
      children: [
        IconButton(
          tooltip: 'Previous week',
          icon: const Icon(Icons.chevron_left),
          onPressed: () => setState(() => _weekStart = _weekStart.subtract(const Duration(days: 7))),
        ),
        Expanded(
          child: Text(
            '${DateFormat('d MMM').format(_weekStart)} – ${DateFormat('d MMM yyyy').format(weekEnd)}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          tooltip: 'Next week',
          icon: const Icon(Icons.chevron_right),
          onPressed: () => setState(() => _weekStart = _weekStart.add(const Duration(days: 7))),
        ),
        TextButton(
          onPressed: () => setState(() => _weekStart = _mondayOf(DateTime.now())),
          child: const Text('Today'),
        ),
      ],
    );

    Widget body;
    if (_error != null) {
      body = Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!, textAlign: TextAlign.center),
          TextButton(onPressed: _load, child: const Text('Try again')),
        ]),
      );
    } else if (_events == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < 7; i++) _DaySection(
              day: _weekStart.add(Duration(days: i)),
              events: _events!,
              onAdd: _add,
              onEdit: _edit,
              onDelete: _delete,
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: Constrained(
        maxWidth: 900,
        child: Column(children: [
          Padding(padding: const EdgeInsets.all(8), child: header),
          Expanded(child: body),
        ]),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
    );
  }
}

class _DaySection extends StatelessWidget {
  const _DaySection({
    required this.day,
    required this.events,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  final DateTime day;
  final List<TimetableEvent> events;
  final void Function(DateTime day) onAdd;
  final void Function(TimetableEvent) onEdit;
  final void Function(TimetableEvent) onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final isToday = day.year == now.year && day.month == now.month && day.day == now.day;
    final items = [
      for (final e in events)
        if (e.occursOn(day)) (event: e, times: e.timesOn(day)),
    ]..sort((a, b) => a.times.$1.compareTo(b.times.$1));

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Text(
              DateFormat('EEEE, d MMM').format(day),
              style: theme.textTheme.titleSmall?.copyWith(
                color: isToday ? theme.colorScheme.primary : null,
                fontWeight: isToday ? FontWeight.bold : null,
              ),
            ),
            if (isToday) ...[const SizedBox(width: 8), const StatusChip('Today', Colors.blue)],
            const Spacer(),
            IconButton(
              tooltip: 'Add on this day',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.add, size: 20),
              onPressed: () => onAdd(day),
            ),
          ]),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('Nothing scheduled', style: TextStyle(color: theme.colorScheme.outline)),
            ),
          for (final item in items)
            Card(
              margin: const EdgeInsets.symmetric(vertical: 4),
              clipBehavior: Clip.antiAlias,
              child: Container(
                decoration: BoxDecoration(
                  border: Border(left: BorderSide(color: parseHexColor(item.event.color), width: 6)),
                ),
                child: ListTile(
                  onTap: () => onEdit(item.event),
                  title: Text(item.event.title),
                  subtitle: Text([
                    '${DateFormat.Hm().format(item.times.$1)} – ${DateFormat.Hm().format(item.times.$2)}',
                    if (item.event.location != null) item.event.location!,
                    if (item.event.repeatDays.isNotEmpty) 'Weekly',
                  ].join('  •  ')),
                  trailing: IconButton(
                    tooltip: 'Delete',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => onDelete(item.event),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
