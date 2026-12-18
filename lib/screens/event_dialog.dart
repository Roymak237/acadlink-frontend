import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models.dart';
import '../widgets/common.dart';

const eventColors = ['#3B82F6', '#10B981', '#F59E0B', '#EF4444', '#8B5CF6', '#EC4899', '#14B8A6', '#6B7280'];

const _dayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Add or edit a timetable event. Pops with the JSON body to send, or null if cancelled.
class EventDialog extends StatefulWidget {
  const EventDialog({super.key, this.event, this.initialDay});

  final TimetableEvent? event;
  final DateTime? initialDay;

  @override
  State<EventDialog> createState() => _EventDialogState();
}

class _EventDialogState extends State<EventDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _location;
  late final TextEditingController _notes;
  late DateTime _date;
  late TimeOfDay _start;
  late TimeOfDay _end;
  late Set<int> _repeatDays;
  late String _color;
  String? _timeError;

  @override
  void initState() {
    super.initState();
    final e = widget.event;
    _title = TextEditingController(text: e?.title);
    _location = TextEditingController(text: e?.location);
    _notes = TextEditingController(text: e?.notes);
    final day = e?.start ?? widget.initialDay ?? DateTime.now();
    _date = DateTime(day.year, day.month, day.day);
    _start = e != null ? TimeOfDay.fromDateTime(e.start) : const TimeOfDay(hour: 9, minute: 0);
    _end = e != null ? TimeOfDay.fromDateTime(e.end) : const TimeOfDay(hour: 10, minute: 0);
    _repeatDays = {...?e?.repeatDays};
    _color = e?.color.toUpperCase() ?? eventColors.first;
    if (!eventColors.contains(_color)) _color = eventColors.first;
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _notes.dispose();
    super.dispose();
  }

  DateTime _at(TimeOfDay t) => DateTime(_date.year, _date.month, _date.day, t.hour, t.minute);

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime(bool isStart) async {
    final picked = await showTimePicker(context: context, initialTime: isStart ? _start : _end);
    if (picked == null) return;
    setState(() {
      if (isStart) {
        // Keep the same length when moving the start time.
        final length = _at(_end).difference(_at(_start));
        _start = picked;
        if (length > Duration.zero) _end = TimeOfDay.fromDateTime(_at(picked).add(length));
      } else {
        _end = picked;
      }
      _timeError = null;
    });
  }

  void _save() {
    final start = _at(_start);
    final end = _at(_end);
    final timesOk = end.isAfter(start);
    setState(() => _timeError = timesOk ? null : 'End time must be after the start time');
    if (!_formKey.currentState!.validate() || !timesOk) return;

    final days = _repeatDays.toList()..sort();
    Navigator.pop(context, <String, dynamic>{
      'title': _title.text.trim(),
      'start_time': toApiTime(start),
      'end_time': toApiTime(end),
      'recurrence_rule': days.isEmpty ? null : 'FREQ=WEEKLY;BYDAY=${days.map((d) => weekdayCodes[d - 1]).join(',')}',
      'color': _color,
      'location': _location.text.trim().isEmpty ? null : _location.text.trim(),
      'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.event == null ? 'Add class or event' : 'Edit event'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _title,
                  autofocus: widget.event == null,
                  maxLength: 200,
                  decoration: const InputDecoration(labelText: 'Title', hintText: 'e.g. CS101 Lecture'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a title' : null,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event),
                  title: Text(DateFormat('EEEE, d MMM yyyy').format(_date)),
                  subtitle: Text(_repeatDays.isEmpty ? 'Date' : 'Repeats from this date'),
                  onTap: _pickDate,
                ),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.schedule),
                        label: Text('Start ${_start.format(context)}'),
                        onPressed: () => _pickTime(true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.schedule),
                        label: Text('End ${_end.format(context)}'),
                        onPressed: () => _pickTime(false),
                      ),
                    ),
                  ],
                ),
                if (_timeError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(_timeError!, style: TextStyle(color: theme.colorScheme.error, fontSize: 12)),
                  ),
                const SizedBox(height: 16),
                Text('Repeat weekly on', style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (var day = 1; day <= 7; day++)
                      FilterChip(
                        label: Text(_dayLabels[day - 1]),
                        selected: _repeatDays.contains(day),
                        onSelected: (on) => setState(() => on ? _repeatDays.add(day) : _repeatDays.remove(day)),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('Colour', style: theme.textTheme.labelLarge),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final hex in eventColors)
                      InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => setState(() => _color = hex),
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: parseHexColor(hex),
                          child: _color == hex ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _location,
                  maxLength: 200,
                  decoration: const InputDecoration(labelText: 'Location (optional)', prefixIcon: Icon(Icons.place)),
                ),
                TextFormField(
                  controller: _notes,
                  maxLines: 3,
                  maxLength: 5000,
                  decoration: const InputDecoration(labelText: 'Notes (optional)'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
