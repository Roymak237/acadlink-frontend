DateTime _parseUtc(String value) => DateTime.parse(value).toLocal();

DateTime? _parseUtcOrNull(Object? value) => value == null ? null : _parseUtc(value as String);

/// Sends a local time to the API as an explicit UTC instant.
String toApiTime(DateTime value) => value.toUtc().toIso8601String();

enum Role { student, admin }

enum ModerationStatus { pending, approved, rejected }

enum Priority { low, medium, high }

enum ReportStatus { underReview, resolved, escalated }

T _enumByName<T extends Enum>(List<T> values, String name, T fallback) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  return fallback;
}

ReportStatus _reportStatus(String value) => switch (value) {
      'resolved' => ReportStatus.resolved,
      'escalated' => ReportStatus.escalated,
      _ => ReportStatus.underReview,
    };

extension ReportStatusLabel on ReportStatus {
  /// The value the API uses (snake_case).
  String get apiName => this == ReportStatus.underReview ? 'under_review' : name;

  String get label => switch (this) {
        ReportStatus.underReview => 'Under review',
        ReportStatus.resolved => 'Resolved',
        ReportStatus.escalated => 'Escalated',
      };
}

class User {
  User({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
    required this.createdAt,
    this.isActive = true,
  });

  final int id;
  final String email;
  final String name;
  final Role role;
  final DateTime createdAt;
  final bool isActive;

  bool get isAdmin => role == Role.admin;

  factory User.fromJson(Map<String, dynamic> json) => User(
        id: json['id'] as int,
        email: json['email'] as String,
        name: json['name'] as String,
        role: _enumByName(Role.values, json['role'] as String, Role.student),
        createdAt: _parseUtc(json['created_at'] as String),
        isActive: json['is_active'] as bool? ?? true,
      );
}

const weekdayCodes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

class TimetableEvent {
  TimetableEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    required this.color,
    this.recurrenceRule,
    this.location,
    this.notes,
  });

  final int id;
  final String title;
  final DateTime start;
  final DateTime end;
  final String color;
  final String? recurrenceRule;
  final String? location;
  final String? notes;

  factory TimetableEvent.fromJson(Map<String, dynamic> json) => TimetableEvent(
        id: json['id'] as int,
        title: json['title'] as String,
        start: _parseUtc(json['start_time'] as String),
        end: _parseUtc(json['end_time'] as String),
        color: json['color'] as String,
        recurrenceRule: json['recurrence_rule'] as String?,
        location: json['location'] as String?,
        notes: json['notes'] as String?,
      );

  /// Weekdays (1 = Monday ... 7 = Sunday) this event repeats on, or empty if it doesn't repeat.
  Set<int> get repeatDays {
    final rule = recurrenceRule;
    if (rule == null || !rule.contains('BYDAY=')) return {};
    return rule
        .split('BYDAY=')
        .last
        .split(',')
        .map((code) => weekdayCodes.indexOf(code) + 1)
        .where((day) => day > 0)
        .toSet();
  }

  /// Whether this event shows up on [day] (a local calendar date).
  bool occursOn(DateTime day) {
    final date = DateTime(day.year, day.month, day.day);
    final firstDay = DateTime(start.year, start.month, start.day);
    if (date.isBefore(firstDay)) return false;
    final days = repeatDays;
    if (days.isEmpty) return date == firstDay;
    return days.contains(date.weekday);
  }

  /// Start and end times moved onto [day], keeping the original time of day.
  (DateTime, DateTime) timesOn(DateTime day) {
    final s = DateTime(day.year, day.month, day.day, start.hour, start.minute);
    return (s, s.add(end.difference(start)));
  }
}

class Note {
  Note({
    required this.id,
    required this.title,
    required this.course,
    required this.fileName,
    required this.fileSize,
    required this.status,
    required this.uploaderId,
    required this.uploaderName,
    required this.createdAt,
    this.description,
    this.rejectionReason,
  });

  final int id;
  final String title;
  final String course;
  final String? description;
  final String fileName;
  final int fileSize;
  final ModerationStatus status;
  final String? rejectionReason;
  final int uploaderId;
  final String uploaderName;
  final DateTime createdAt;

  factory Note.fromJson(Map<String, dynamic> json) => Note(
        id: json['id'] as int,
        title: json['title'] as String,
        course: json['course'] as String,
        description: json['description'] as String?,
        fileName: json['file_name'] as String,
        fileSize: json['file_size'] as int,
        status: _enumByName(ModerationStatus.values, json['status'] as String, ModerationStatus.pending),
        rejectionReason: json['rejection_reason'] as String?,
        uploaderId: json['uploader_id'] as int,
        uploaderName: json['uploader_name'] as String,
        createdAt: _parseUtc(json['created_at'] as String),
      );
}

class Announcement {
  Announcement({
    required this.id,
    required this.title,
    required this.course,
    required this.content,
    required this.priority,
    required this.status,
    required this.authorId,
    required this.authorName,
    required this.createdAt,
    this.rejectionReason,
  });

  final int id;
  final String title;
  final String course;
  final String content;
  final Priority priority;
  final ModerationStatus status;
  final String? rejectionReason;
  final int authorId;
  final String authorName;
  final DateTime createdAt;

  factory Announcement.fromJson(Map<String, dynamic> json) => Announcement(
        id: json['id'] as int,
        title: json['title'] as String,
        course: json['course'] as String,
        content: json['content'] as String,
        priority: _enumByName(Priority.values, json['priority'] as String, Priority.medium),
        status: _enumByName(ModerationStatus.values, json['status'] as String, ModerationStatus.pending),
        rejectionReason: json['rejection_reason'] as String?,
        authorId: json['author_id'] as int,
        authorName: json['author_name'] as String,
        createdAt: _parseUtc(json['created_at'] as String),
      );
}

class Report {
  Report({
    required this.id,
    required this.type,
    required this.content,
    required this.priority,
    required this.status,
    required this.reporterName,
    required this.createdAt,
    this.reportedUser,
    this.resolutionNote,
    this.handledAt,
  });

  final int id;
  final String type;
  final String? reportedUser;
  final String content;
  final Priority priority;
  final ReportStatus status;
  final String? resolutionNote;
  final String reporterName;
  final DateTime createdAt;
  final DateTime? handledAt;

  factory Report.fromJson(Map<String, dynamic> json) => Report(
        id: json['id'] as int,
        type: json['type'] as String,
        reportedUser: json['reported_user'] as String?,
        content: json['content'] as String,
        priority: _enumByName(Priority.values, json['priority'] as String, Priority.medium),
        status: _reportStatus(json['status'] as String),
        resolutionNote: json['resolution_note'] as String?,
        reporterName: json['reporter_name'] as String,
        createdAt: _parseUtc(json['created_at'] as String),
        handledAt: _parseUtcOrNull(json['handled_at']),
      );
}

class ActivityItem {
  ActivityItem({required this.kind, required this.title, required this.status, required this.createdAt});

  final String kind;
  final String title;
  final String status;
  final DateTime createdAt;

  factory ActivityItem.fromJson(Map<String, dynamic> json) => ActivityItem(
        kind: json['kind'] as String,
        title: json['title'] as String,
        status: json['status'] as String,
        createdAt: _parseUtc(json['created_at'] as String),
      );
}

class AdminStats {
  AdminStats({
    required this.pendingNotes,
    required this.pendingAnnouncements,
    required this.totalUsers,
    required this.activeReports,
    required this.recentActivity,
  });

  final int pendingNotes;
  final int pendingAnnouncements;
  final int totalUsers;
  final int activeReports;
  final List<ActivityItem> recentActivity;

  factory AdminStats.fromJson(Map<String, dynamic> json) => AdminStats(
        pendingNotes: json['pending_notes'] as int,
        pendingAnnouncements: json['pending_announcements'] as int,
        totalUsers: json['total_users'] as int,
        activeReports: json['active_reports'] as int,
        recentActivity: (json['recent_activity'] as List)
            .map((e) => ActivityItem.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
