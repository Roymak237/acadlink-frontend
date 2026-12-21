import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

/// A file picked by the user, ready to upload. Works on web too (bytes, no path).
class UploadFile {
  UploadFile({required this.name, required this.bytes});

  final String name;
  final List<int> bytes;
}

/// One page of a list endpoint. Also tolerates a legacy plain-list response.
class PageResult<T> {
  const PageResult({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
    required this.pages,
  });

  final List<T> items;
  final int total;
  final int page;
  final int pageSize;
  final int pages;

  bool get hasMore => page < pages;
}

class ApiClient {
  ApiClient({http.Client? client, String? baseUrl})
      : _http = client ?? http.Client(),
        _explicitBaseUrl = baseUrl,
        baseUrl = baseUrl ?? AppConfig.apiBaseUrl;

  final http.Client _http;
  final String? _explicitBaseUrl;
  String baseUrl;
  String? _resolvedBaseUrl;
  static const _timeout = Duration(seconds: 30);

  String? token;

  /// Called when the server rejects the saved token, so the app can log out.
  void Function()? onUnauthorized;

  Uri _uri(String path, [Map<String, String?>? query]) {
    final params = <String, String>{
      for (final entry in (query ?? const {}).entries)
        if (entry.value != null && entry.value!.isNotEmpty) entry.key: entry.value!,
    };
    return Uri.parse('$baseUrl/api$path').replace(queryParameters: params.isEmpty ? null : params);
  }

  Map<String, String> get _headers => {
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<dynamic> _send(Future<http.Response> Function() request) async {
    final candidates = _explicitBaseUrl != null
        ? <String>[_explicitBaseUrl]
        : _resolvedBaseUrl != null
            ? [_resolvedBaseUrl!]
            : AppConfig.apiBaseUrls;
    http.Response? res;
    ApiException? failure;
    for (final candidate in candidates) {
      baseUrl = candidate;
      try {
        res = await request().timeout(_timeout);
        _resolvedBaseUrl = candidate;
        break;
      } on TimeoutException {
        failure = ApiException('The server took too long to respond.');
      } on http.ClientException {
        failure = ApiException(
          "Can't reach the server at $candidate. Is the backend running?",
        );
      }
    }
    if (res == null) throw failure!;
    return _decode(res);
  }

  dynamic _decode(http.Response res) {
    final body = res.body.isEmpty ? null : _tryJson(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) return body;

    if (res.statusCode == 401 && token != null) onUnauthorized?.call();
    throw ApiException(_errorMessage(body, res.statusCode), statusCode: res.statusCode);
  }

  static dynamic _tryJson(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      return text;
    }
  }

  static String _errorMessage(dynamic body, int status) {
    if (body is Map && body['detail'] != null) {
      final detail = body['detail'];
      if (detail is String) return detail;
      // FastAPI validation errors: [{"loc": [...], "msg": "..."}]
      if (detail is List && detail.isNotEmpty) {
        return detail.map((e) {
          if (e is! Map) return e.toString();
          final loc = (e['loc'] as List?)?.where((p) => p != 'body').join('.') ?? '';
          final msg = (e['msg'] as String? ?? 'Invalid value').replaceFirst('Value error, ', '');
          return loc.isEmpty ? msg : '$loc: $msg';
        }).join('\n');
      }
    }
    return 'Request failed ($status).';
  }

  Future<dynamic> _get(String path, [Map<String, String?>? query]) =>
      _send(() => _http.get(_uri(path, query), headers: _headers));

  Future<dynamic> _post(String path, [Object? body]) => _send(() => _http.post(
        _uri(path),
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode(body ?? const {}),
      ));

  Future<dynamic> _patch(String path, Object body) => _send(() => _http.patch(
        _uri(path),
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ));

  Future<void> _delete(String path) => _send(() => _http.delete(_uri(path), headers: _headers));

  List<T> _list<T>(dynamic body, T Function(Map<String, dynamic>) parse) =>
      (body as List).map((e) => parse(e as Map<String, dynamic>)).toList();

  Future<PageResult<T>> _getPage<T>(
    String path,
    Map<String, String?>? query,
    T Function(Map<String, dynamic>) parse,
  ) async {
    final body = await _get(path, query);
    if (body is List) {
      final items = body.map((e) => parse(e as Map<String, dynamic>)).toList();
      return PageResult(
        items: items,
        total: items.length,
        page: 1,
        pageSize: items.length,
        pages: items.isEmpty ? 0 : 1,
      );
    }
    final map = body as Map<String, dynamic>;
    return PageResult(
      items: (map['items'] as List).map((e) => parse(e as Map<String, dynamic>)).toList(),
      total: map['total'] as int,
      page: map['page'] as int,
      pageSize: map['page_size'] as int,
      pages: map['pages'] as int,
    );
  }

  // ---------- Auth ----------

  Future<(String, User)> login(String email, String password) async {
    final body = await _post('/auth/login', {'email': email, 'password': password});
    return (body['access_token'] as String, User.fromJson(body['user'] as Map<String, dynamic>));
  }

  Future<(String, User)> register(String name, String email, String password, {String? adminCode}) async {
    final code = adminCode?.trim();
    final body = await _post('/auth/register', {
      'name': name,
      'email': email,
      'password': password,
      if (code != null && code.isNotEmpty) 'admin_code': code,
    });
    return (body['access_token'] as String, User.fromJson(body['user'] as Map<String, dynamic>));
  }

  Future<User> me() async => User.fromJson(await _get('/auth/me') as Map<String, dynamic>);

  Future<User> updateProfile(String name) async =>
      User.fromJson(await _patch('/auth/me', {'name': name}) as Map<String, dynamic>);

  Future<void> changePassword(String current, String next) =>
      _send(() => _http.post(
            _uri('/auth/change-password'),
            headers: {..._headers, 'Content-Type': 'application/json'},
            body: jsonEncode({'current_password': current, 'new_password': next}),
          ));

  // ---------- Timetable ----------

  Future<List<TimetableEvent>> events() async => _list(await _get('/timetable/events'), TimetableEvent.fromJson);

  Future<TimetableEvent> createEvent(Map<String, dynamic> data) async =>
      TimetableEvent.fromJson(await _post('/timetable/events', data) as Map<String, dynamic>);

  Future<TimetableEvent> updateEvent(int id, Map<String, dynamic> data) async =>
      TimetableEvent.fromJson(await _patch('/timetable/events/$id', data) as Map<String, dynamic>);

  Future<void> deleteEvent(int id) => _delete('/timetable/events/$id');

  // ---------- Notes ----------

  Future<PageResult<Note>> notes({String? query, String? course, int page = 1, int pageSize = 20}) async =>
      _getPage(
        '/notes',
        {'q': query, 'course': course, 'page': '$page', 'page_size': '$pageSize'},
        Note.fromJson,
      );

  Future<PageResult<Note>> myNotes({int page = 1, int pageSize = 20}) async =>
      _getPage('/notes/mine', {'page': '$page', 'page_size': '$pageSize'}, Note.fromJson);

  Future<Note> uploadNote({
    required String title,
    required String course,
    String? description,
    required UploadFile file,
  }) async {
    final body = await _send(() async {
      final request = http.MultipartRequest('POST', _uri('/notes'))
        ..headers.addAll(_headers)
        ..fields['title'] = title
        ..fields['course'] = course
        ..files.add(http.MultipartFile.fromBytes('file', file.bytes, filename: file.name));
      if (description != null && description.isNotEmpty) request.fields['description'] = description;
      return http.Response.fromStream(await _http.send(request));
    });
    return Note.fromJson(body as Map<String, dynamic>);
  }

  Future<Note> updateNote(
    int id, {
    required String title,
    required String course,
    String? description,
  }) async =>
      Note.fromJson(await _patch('/notes/$id', {
        'title': title,
        'course': course,
        'description': description,
      }) as Map<String, dynamic>);

  Future<void> deleteNote(int id) => _delete('/notes/$id');

  Future<String> noteDownloadUrl(int id) async {
    final body = await _post('/notes/$id/download-link');
    return body['url'] as String;
  }

  Future<PageResult<Note>> noteQueue({
    ModerationStatus status = ModerationStatus.pending,
    int page = 1,
    int pageSize = 20,
  }) async =>
      _getPage(
        '/notes/admin/queue',
        {'status': status.name, 'page': '$page', 'page_size': '$pageSize'},
        Note.fromJson,
      );

  Future<void> approveNote(int id) => _post('/notes/$id/approve');

  Future<void> rejectNote(int id, String? reason) => _post('/notes/$id/reject', {'reason': reason});

  // ---------- Announcements ----------

  Future<PageResult<Announcement>> announcements({int page = 1, int pageSize = 20}) async =>
      _getPage('/announcements', {'page': '$page', 'page_size': '$pageSize'}, Announcement.fromJson);

  Future<PageResult<Announcement>> myAnnouncements({int page = 1, int pageSize = 20}) async =>
      _getPage('/announcements/mine', {'page': '$page', 'page_size': '$pageSize'}, Announcement.fromJson);

  Future<Announcement> createAnnouncement({
    required String title,
    required String course,
    required String content,
    required Priority priority,
  }) async =>
      Announcement.fromJson(await _post('/announcements', {
        'title': title,
        'course': course,
        'content': content,
        'priority': priority.name,
      }) as Map<String, dynamic>);

  Future<Announcement> updateAnnouncement(
    int id, {
    required String title,
    required String course,
    required String content,
    required Priority priority,
  }) async =>
      Announcement.fromJson(await _patch('/announcements/$id', {
        'title': title,
        'course': course,
        'content': content,
        'priority': priority.name,
      }) as Map<String, dynamic>);

  Future<void> deleteAnnouncement(int id) => _delete('/announcements/$id');

  Future<PageResult<Announcement>> announcementQueue({
    ModerationStatus status = ModerationStatus.pending,
    int page = 1,
    int pageSize = 20,
  }) async =>
      _getPage(
        '/announcements/admin/queue',
        {'status': status.name, 'page': '$page', 'page_size': '$pageSize'},
        Announcement.fromJson,
      );

  Future<void> approveAnnouncement(int id) => _post('/announcements/$id/approve');

  Future<void> rejectAnnouncement(int id, String? reason) =>
      _post('/announcements/$id/reject', {'reason': reason});

  // ---------- Reports ----------

  Future<void> createReport({
    required String type,
    String? reportedUser,
    required String content,
    required Priority priority,
  }) =>
      _post('/reports', {
        'type': type,
        'reported_user': reportedUser,
        'content': content,
        'priority': priority.name,
      });

  Future<List<Report>> myReports() async => _list(await _get('/reports/mine'), Report.fromJson);

  Future<List<Report>> reports({ReportStatus? status}) async =>
      _list(await _get('/reports', {'status': status?.apiName}), Report.fromJson);

  Future<void> resolveReport(int id, String? note) => _post('/reports/$id/resolve', {'note': note});

  Future<void> escalateReport(int id, String? note) => _post('/reports/$id/escalate', {'note': note});

  // ---------- Admin ----------

  Future<AdminStats> adminStats() async => AdminStats.fromJson(await _get('/admin/stats') as Map<String, dynamic>);

  Future<PageResult<User>> users({String? query, int page = 1, int pageSize = 20}) async =>
      _getPage('/admin/users', {'q': query, 'page': '$page', 'page_size': '$pageSize'}, User.fromJson);

  Future<User> setRole(int userId, Role role) async =>
      User.fromJson(await _patch('/admin/users/$userId/role', {'role': role.name}) as Map<String, dynamic>);

  Future<User> setUserActive(int userId, bool active) async => User.fromJson(
      await _patch('/admin/users/$userId/status', {'is_active': active}) as Map<String, dynamic>);

  Future<void> deleteUser(int userId) => _delete('/admin/users/$userId');
}
