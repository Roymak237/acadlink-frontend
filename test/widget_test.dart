import 'dart:convert';

import 'package:acadlink/main.dart';
import 'package:acadlink/models.dart';
import 'package:acadlink/screens/admin_screen.dart';
import 'package:acadlink/screens/announcements_screen.dart';
import 'package:acadlink/screens/notes_screen.dart';
import 'package:acadlink/screens/report_screen.dart';
import 'package:acadlink/services/api_client.dart';
import 'package:acadlink/services/auth_state.dart';
import 'package:acadlink/widgets/common.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _user({String role = 'student'}) => {
      'id': 1,
      'email': 'sam@uni.edu',
      'name': 'Sam Student',
      'role': role,
      'is_active': true,
      'created_at': '2025-01-01T00:00:00Z',
    };

Map<String, dynamic> _note({required int id, required String title, required String status}) => {
      'id': id,
      'title': title,
      'course': 'CS101',
      'description': null,
      'file_name': 'notes.pdf',
      'file_size': 1024,
      'content_type': 'application/pdf',
      'status': status,
      'rejection_reason': null,
      'uploader_id': 1,
      'uploader_name': 'Sam Student',
      'created_at': '2025-01-01T00:00:00Z',
      'reviewed_at': null,
    };

void main() {
  group('models', () {
    test('weekly event occurs on its repeat days from its start date', () {
      final event = TimetableEvent.fromJson({
        'id': 1,
        'title': 'CS101',
        // Monday 6 Jan 2025, 09:00 local (built from local time so the test is timezone-proof).
        'start_time': DateTime(2025, 1, 6, 9).toUtc().toIso8601String(),
        'end_time': DateTime(2025, 1, 6, 10, 30).toUtc().toIso8601String(),
        'recurrence_rule': 'FREQ=WEEKLY;BYDAY=MO,WE',
        'color': '#3B82F6',
      });

      expect(event.repeatDays, {1, 3});
      expect(event.occursOn(DateTime(2025, 1, 6)), isTrue); // Mon
      expect(event.occursOn(DateTime(2025, 1, 8)), isTrue); // Wed
      expect(event.occursOn(DateTime(2025, 1, 9)), isFalse); // Thu
      expect(event.occursOn(DateTime(2024, 12, 30)), isFalse); // Mon before it starts

      final (start, end) = event.timesOn(DateTime(2025, 1, 15));
      expect(start, DateTime(2025, 1, 15, 9));
      expect(end, DateTime(2025, 1, 15, 10, 30));
    });

    test('one-off event only occurs on its own day', () {
      final event = TimetableEvent.fromJson({
        'id': 2,
        'title': 'Exam',
        'start_time': DateTime(2025, 3, 3, 14).toUtc().toIso8601String(),
        'end_time': DateTime(2025, 3, 3, 16).toUtc().toIso8601String(),
        'recurrence_rule': null,
        'color': '#EF4444',
      });
      expect(event.occursOn(DateTime(2025, 3, 3)), isTrue);
      expect(event.occursOn(DateTime(2025, 3, 10)), isFalse);
    });

    test('report status maps to the API name', () {
      expect(ReportStatus.underReview.apiName, 'under_review');
      expect(ReportStatus.resolved.apiName, 'resolved');
    });
  });

  group('ApiClient', () {
    test('turns FastAPI validation errors into readable messages', () async {
      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((_) async => http.Response(
              jsonEncode({
                'detail': [
                  {'loc': ['body', 'password'], 'msg': 'String should have at least 8 characters'},
                ],
              }),
              422,
            )),
      );
      await expectLater(
        api.register('Sam', 'sam@uni.edu', 'short'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('password'))),
      );
    });

    test('register sends the admin code only when provided', () async {
      final bodies = <Map<String, dynamic>>[];
      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          bodies.add(body);
          return http.Response(
            jsonEncode({
              'access_token': 't',
              'token_type': 'bearer',
              'user': _user(role: bodies.length == 1 ? 'admin' : 'student'),
            }),
            201,
          );
        }),
      );

      final (_, admin) = await api.register('Ada', 'ada@uni.edu', 'longenough', adminCode: '  secret  ');
      expect(bodies.first, {
        'name': 'Ada',
        'email': 'ada@uni.edu',
        'password': 'longenough',
        'admin_code': 'secret',
      });
      expect(admin.isAdmin, isTrue);

      final (_, student) = await api.register('Sam', 'sam@uni.edu', 'longenough');
      expect(bodies.last, {'name': 'Sam', 'email': 'sam@uni.edu', 'password': 'longenough'});
      expect(student.isAdmin, isFalse);
    });

    test('sends the bearer token and reports 401s', () async {
      String? seenAuth;
      var unauthorized = false;
      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          seenAuth = request.headers['Authorization'];
          return http.Response(jsonEncode({'detail': 'Invalid token'}), 401);
        }),
      )
        ..token = 'abc'
        ..onUnauthorized = () => unauthorized = true;

      await expectLater(api.me(), throwsA(isA<ApiException>()));
      expect(seenAuth, 'Bearer abc');
      expect(unauthorized, isTrue);
    });

    test('falls back from adb reverse localhost to emulator host on Android', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final hosts = <String>[];
      final api = ApiClient(
        client: MockClient((request) async {
          hosts.add(request.url.host);
          if (request.url.host == '127.0.0.1') {
            throw http.ClientException('Connection refused', request.url);
          }
          return http.Response(
            jsonEncode({'access_token': 't', 'token_type': 'bearer', 'user': _user()}),
            200,
          );
        }),
      );

      final (token, _) = await api.login('sam@uni.edu', 'correct-horse-1');

      expect(token, 't');
      expect(hosts, ['127.0.0.1', '10.0.2.2']);
    });

    test('reads a paginated list response and its next-page info', () async {
      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          expect(request.url.queryParameters['page'], '2');
          expect(request.url.queryParameters['page_size'], '2');
          return http.Response(
            jsonEncode({
              'items': [_note(id: 2, title: 'Older note', status: 'approved')],
              'total': 3,
              'page': 2,
              'page_size': 2,
              'pages': 2,
            }),
            200,
          );
        }),
      );

      final page = await api.notes(page: 2, pageSize: 2);
      expect(page.items.single.id, 2);
      expect(page.total, 3);
      expect(page.page, 2);
      expect(page.hasMore, isFalse);
    });

    test('updates a pending note and announcement with PATCH', () async {
      final seen = <String>[];
      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          seen.add('${request.method} ${request.url.path}');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (request.url.path == '/api/notes/7') {
            expect(body, {'title': 'Fixed title', 'course': 'CS202', 'description': null});
            return http.Response(
              jsonEncode({
                ..._note(id: 7, title: 'Fixed title', status: 'pending'),
                'course': 'CS202',
              }),
              200,
            );
          }
          expect(request.url.path, '/api/announcements/3');
          expect(body, {
            'title': 'Updated notice',
            'course': 'All Courses',
            'content': 'New body',
            'priority': 'high',
          });
          return http.Response(
            jsonEncode({
              'id': 3,
              'title': 'Updated notice',
              'course': 'All Courses',
              'content': 'New body',
              'priority': 'high',
              'status': 'pending',
              'rejection_reason': null,
              'author_id': 1,
              'author_name': 'Sam Student',
              'created_at': '2025-01-01T00:00:00Z',
              'reviewed_at': null,
            }),
            200,
          );
        }),
      );

      final note = await api.updateNote(7, title: 'Fixed title', course: 'CS202', description: null);
      expect(note.title, 'Fixed title');
      expect(note.course, 'CS202');
      final announcement = await api.updateAnnouncement(
        3,
        title: 'Updated notice',
        course: 'All Courses',
        content: 'New body',
        priority: Priority.high,
      );
      expect(announcement.title, 'Updated notice');
      expect(announcement.priority, Priority.high);
      expect(seen, ['PATCH /api/notes/7', 'PATCH /api/announcements/3']);
    });

    test('admin user status and delete call the admin endpoints', () async {
      final seen = <String>[];
      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          seen.add('${request.method} ${request.url.path} ${request.body}');
          if (request.method == 'PATCH') {
            expect(jsonDecode(request.body), {'is_active': false});
            return http.Response(jsonEncode({..._user(), 'is_active': false}), 200);
          }
          return http.Response('', 204);
        }),
      );

      final suspended = await api.setUserActive(1, false);
      expect(suspended.isActive, isFalse);
      await api.deleteUser(2);
      expect(seen, [
        'PATCH /api/admin/users/1/status {"is_active":false}',
        'DELETE /api/admin/users/2 ',
      ]);
    });
  });

  group('app', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('signIn with remember: false does not persist the token', () async {
      SharedPreferences.setMockInitialValues({'acadlink.token': 'stale'});
      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((_) async => http.Response(
              jsonEncode({'access_token': 'fresh', 'token_type': 'bearer', 'user': _user()}),
              200,
            )),
      );
      final auth = AuthState(api);
      await auth.signIn('sam@uni.edu', 'correct-horse-1', remember: false);

      expect(auth.status, AuthStatus.signedIn);
      expect(api.token, 'fresh');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('acadlink.token'), isNull);
    });

    test('signIn with remember: true persists the token', () async {
      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((_) async => http.Response(
              jsonEncode({'access_token': 'fresh', 'token_type': 'bearer', 'user': _user()}),
              200,
            )),
      );
      final auth = AuthState(api);
      await auth.signIn('sam@uni.edu', 'correct-horse-1');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('acadlink.token'), 'fresh');
    });

    testWidgets('shows the login screen, signs in, and lands on the timetable', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          final path = request.url.path;
          if (path == '/api/auth/login') {
            return http.Response(jsonEncode({'access_token': 't', 'token_type': 'bearer', 'user': _user()}), 200);
          }
          if (path == '/api/timetable/events') return http.Response('[]', 200);
          return http.Response(jsonEncode({'detail': 'Not found'}), 404);
        }),
      );
      final auth = AuthState(api);
      await auth.restore();

      await tester.pumpWidget(AcadLinkApp(api: api, auth: auth));
      // The brand panel runs a looping marquee, so the login screen never
      // "settles"; pump a couple of frames instead of pumpAndSettle.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Sign in to carry on.'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), 'sam@uni.edu');
      await tester.enterText(find.byType(TextFormField).at(1), 'correct-horse-1');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(auth.status, AuthStatus.signedIn);
      expect(find.text('Timetable'), findsWidgets);
      expect(find.text('Admin'), findsNothing); // students don't see the admin tab
      expect(api.token, 't');
    });

    testWidgets('forgot-password link explains how to get a reset', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = ApiClient(baseUrl: 'http://test');
      final auth = AuthState(api);
      await auth.restore();

      await tester.pumpWidget(AcadLinkApp(api: api, auth: auth));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.text('Forgot password?'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Forgot your password?'), findsOneWidget);
      expect(find.textContaining('Ask an administrator'), findsOneWidget);
    });

    testWidgets('report screen lists my reports with status and admin note', (tester) async {
      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          if (request.url.path == '/api/reports/mine') {
            return http.Response(
              jsonEncode([
                {
                  'id': 1,
                  'type': 'Spam',
                  'reported_user': 'spammer',
                  'content': 'Ads everywhere',
                  'priority': 'medium',
                  'status': 'resolved',
                  'resolution_note': 'Handled',
                  'reporter_id': 1,
                  'reporter_name': 'Sam Student',
                  'created_at': '2025-01-01T00:00:00Z',
                  'handled_at': '2025-01-02T00:00:00Z',
                }
              ]),
              200,
            );
          }
          return http.Response(jsonEncode({'detail': 'Not found'}), 404);
        }),
      );

      await tester.pumpWidget(Provider<ApiClient>.value(
        value: api,
        child: const MaterialApp(home: Scaffold(body: ReportScreen())),
      ));
      await tester.pump();
      await tester.tap(find.text('My reports'));
      await tester.pumpAndSettle();

      expect(find.text('Spam'), findsOneWidget);
      expect(find.text('Resolved'), findsOneWidget);
      expect(find.text('Admin note: Handled'), findsOneWidget);
    });

    testWidgets('admin notes queue filters by moderation status', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          if (request.url.path == '/api/admin/stats') {
            return http.Response(
              jsonEncode({
                'pending_notes': 1,
                'pending_announcements': 0,
                'total_users': 1,
                'active_reports': 0,
                'recent_activity': [],
              }),
              200,
            );
          }
          if (request.url.path == '/api/notes/admin/queue') {
            final status = request.url.queryParameters['status'];
            if (status == 'approved') {
              return http.Response(jsonEncode([_note(id: 2, title: 'Approved note', status: 'approved')]), 200);
            }
            return http.Response(jsonEncode([_note(id: 1, title: 'Pending note', status: 'pending')]), 200);
          }
          return http.Response('[]', 200);
        }),
      );
      final auth = AuthState(api);

      await tester.pumpWidget(MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<AuthState>.value(value: auth),
        ],
        child: const MaterialApp(home: Scaffold(body: AdminScreen())),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Notes'));
      await tester.pumpAndSettle();
      expect(find.text('Pending note'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Approved'));
      await tester.pumpAndSettle();
      expect(find.text('Approved note'), findsOneWidget);
      expect(find.text('Pending note'), findsNothing);
    });

    testWidgets('admin can suspend and delete users from the Users tab', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'acadlink.token': 't'});

      final me = {..._user(role: 'admin'), 'id': 1, 'email': 'admin@uni.edu', 'name': 'Ada Admin'};
      var users = [
        me,
        {..._user(), 'id': 2, 'email': 'sam@uni.edu', 'name': 'Sam Student'},
        {..._user(), 'id': 3, 'email': 'blocked@uni.edu', 'name': 'Blocked User', 'is_active': false},
      ];
      final calls = <String>[];
      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          final path = request.url.path;
          if (path == '/api/auth/me') return http.Response(jsonEncode(me), 200);
          if (path == '/api/admin/users') {
            return http.Response(
              jsonEncode({
                'items': users,
                'total': users.length,
                'page': 1,
                'page_size': 20,
                'pages': 1,
              }),
              200,
            );
          }
          if (request.method == 'PATCH' && path == '/api/admin/users/2/status') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            calls.add('PATCH ${body['is_active']}');
            users = [
              for (final u in users) u['id'] == 2 ? {...u, 'is_active': body['is_active']} : u,
            ];
            return http.Response(jsonEncode(users.firstWhere((u) => u['id'] == 2)), 200);
          }
          if (request.method == 'DELETE' && path == '/api/admin/users/3') {
            calls.add('DELETE 3');
            users = users.where((u) => u['id'] != 3).toList();
            return http.Response('', 204);
          }
          return http.Response('[]', 200);
        }),
      );
      final auth = AuthState(api);
      await auth.restore();

      await tester.pumpWidget(MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<AuthState>.value(value: auth),
        ],
        child: const MaterialApp(home: Scaffold(body: AdminScreen())),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Users'));
      await tester.pumpAndSettle();

      expect(find.text('Sam Student'), findsOneWidget);
      expect(find.text('Blocked User'), findsOneWidget);
      expect(find.text('Suspended'), findsOneWidget);
      expect(find.byTooltip('User actions'), findsNWidgets(2));

      // Suspend the active student through the row menu.
      await tester.tap(find.byTooltip('User actions').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suspend'));
      await tester.pumpAndSettle();
      expect(find.text('Suspend user?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Suspend'));
      await tester.pumpAndSettle();
      expect(calls, ['PATCH false']);
      expect(find.text('Suspended'), findsNWidgets(2));

      // Delete the already suspended second account.
      await tester.tap(find.byTooltip('User actions').at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete user'));
      await tester.pumpAndSettle();
      expect(find.text('Delete user?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete user'));
      await tester.pumpAndSettle();
      expect(calls, ['PATCH false', 'DELETE 3']);
      expect(find.text('Blocked User'), findsNothing);
    });

    testWidgets('paginated list loads the next page on demand', (tester) async {
      final loadedPages = <int>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AsyncList<int>(
            loadPage: (page) async {
              loadedPages.add(page);
              return page == 1
                  ? const PageResult(items: [1, 2], total: 3, page: 1, pageSize: 2, pages: 2)
                  : const PageResult(items: [3], total: 3, page: 2, pageSize: 2, pages: 2);
            },
            itemBuilder: (context, item, reload) => Text('Item $item'),
            emptyText: 'Nothing here.',
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Item 1'), findsOneWidget);
      expect(find.text('Item 3'), findsNothing);
      expect(find.text('Load more'), findsOneWidget);

      await tester.tap(find.text('Load more'));
      await tester.pumpAndSettle();
      expect(loadedPages, [1, 2]);
      expect(find.text('Item 3'), findsOneWidget);
      expect(find.text('Load more'), findsNothing);
    });

    testWidgets('owner can edit a pending note from My uploads', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'acadlink.token': 't'});

      var current = _note(id: 1, title: 'Original title', status: 'pending');
      final approved = _note(id: 2, title: 'Approved note', status: 'approved');
      var patchCalls = 0;
      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          final path = request.url.path;
          if (path == '/api/auth/me') return http.Response(jsonEncode(_user()), 200);
          if (path == '/api/notes/mine') {
            return http.Response(
              jsonEncode({
                'items': [current, approved],
                'total': 2,
                'page': 1,
                'page_size': 20,
                'pages': 1,
              }),
              200,
            );
          }
          if (request.method == 'PATCH' && path == '/api/notes/1') {
            patchCalls++;
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['title'], 'Updated title');
            expect(body['description'], 'Updated description');
            current = {...current, ...body};
            return http.Response(jsonEncode(current), 200);
          }
          return http.Response('[]', 200);
        }),
      );
      final auth = AuthState(api);
      await auth.restore();

      await tester.pumpWidget(MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<AuthState>.value(value: auth),
        ],
        child: const MaterialApp(home: Scaffold(body: NotesScreen())),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('My uploads'));
      await tester.pumpAndSettle();
      expect(find.text('Original title'), findsOneWidget);
      expect(find.text('Approved note'), findsOneWidget);
      // Only the pending upload can be edited.
      expect(find.byTooltip('Edit'), findsOneWidget);

      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit note'), findsOneWidget);
      final fields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField));
      await tester.enterText(fields.at(0), 'Updated title');
      await tester.enterText(fields.at(2), 'Updated description');
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Save'),
      ));
      await tester.pumpAndSettle();

      expect(patchCalls, 1);
      expect(find.text('Updated title'), findsOneWidget);
      expect(find.text('Original title'), findsNothing);
    });

    testWidgets('author can edit a pending announcement from My posts', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'acadlink.token': 't'});

      var current = {
        'id': 4,
        'title': 'Original notice',
        'course': 'All Courses',
        'content': 'Original body',
        'priority': 'medium',
        'status': 'pending',
        'rejection_reason': null,
        'author_id': 1,
        'author_name': 'Sam Student',
        'created_at': '2025-01-01T00:00:00Z',
        'reviewed_at': null,
      };
      final approved = {
        ...current,
        'id': 5,
        'title': 'Published notice',
        'status': 'approved',
      };
      var patchCalls = 0;
      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          final path = request.url.path;
          if (path == '/api/auth/me') return http.Response(jsonEncode(_user()), 200);
          if (path == '/api/announcements/mine') {
            return http.Response(
              jsonEncode({
                'items': [current, approved],
                'total': 2,
                'page': 1,
                'page_size': 20,
                'pages': 1,
              }),
              200,
            );
          }
          if (request.method == 'PATCH' && path == '/api/announcements/4') {
            patchCalls++;
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['title'], 'Updated notice');
            expect(body['content'], 'Updated body');
            expect(body['priority'], 'high');
            current = {...current, ...body};
            return http.Response(jsonEncode(current), 200);
          }
          return http.Response('[]', 200);
        }),
      );
      final auth = AuthState(api);
      await auth.restore();

      await tester.pumpWidget(MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<AuthState>.value(value: auth),
        ],
        child: const MaterialApp(home: Scaffold(body: AnnouncementsScreen())),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('My posts'));
      await tester.pumpAndSettle();
      expect(find.text('Original notice'), findsOneWidget);
      expect(find.text('Published notice'), findsOneWidget);
      expect(find.byTooltip('Edit'), findsOneWidget);

      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit announcement'), findsOneWidget);
      final fields = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField));
      await tester.enterText(fields.at(0), 'Updated notice');
      await tester.enterText(fields.at(2), 'Updated body');
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('High')));
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Save'),
      ));
      await tester.pumpAndSettle();

      expect(patchCalls, 1);
      expect(find.text('Updated notice'), findsOneWidget);
      expect(find.text('Original notice'), findsNothing);
      expect(current['priority'], 'high');
    });

    testWidgets('login screen uses the bundled brand image and real feature highlights', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});

      final api = ApiClient(baseUrl: 'http://test');
      final auth = AuthState(api);
      await auth.restore();

      await tester.pumpWidget(AcadLinkApp(api: api, auth: auth));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Everything in one place'), findsOneWidget);
      expect(find.text('Notes library'), findsWidgets);
      expect(find.text('Announcements'), findsWidgets);
      expect(find.text('Maya Chen'), findsNothing);
      expect(find.text('Northbridge'), findsNothing);
      expect(find.text('Trusted across campus'), findsNothing);

      final asset = await rootBundle.load('assets/login_brand.webp');
      expect(asset.lengthInBytes, greaterThan(0));
      expect(find.byType(BackdropFilter), findsWidgets);
    });

    testWidgets('registration accepts an admin access code and lands as admin', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});

      Map<String, dynamic>? registerBody;
      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          if (request.url.path == '/api/auth/register') {
            registerBody = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'access_token': 't',
                'token_type': 'bearer',
                'user': {..._user(role: 'admin'), 'email': 'ada@uni.edu', 'name': 'Ada Lovelace'},
              }),
              201,
            );
          }
          if (request.url.path == '/api/timetable/events') return http.Response('[]', 200);
          return http.Response('[]', 200);
        }),
      );
      final auth = AuthState(api);
      await auth.restore();

      await tester.pumpWidget(AcadLinkApp(api: api, auth: auth));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.text('Create an account'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Admin access code (optional)'), findsOneWidget);

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Ada Lovelace');
      await tester.enterText(fields.at(1), 'ada@uni.edu');
      await tester.enterText(fields.at(2), 'correct-horse-1');
      await tester.enterText(fields.at(3), 'campus-secret');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Create account'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(registerBody?['email'], 'ada@uni.edu');
      expect(registerBody?['admin_code'], 'campus-secret');
      expect(auth.isAdmin, isTrue);
      expect(find.text('Admin'), findsOneWidget);
    });

    testWidgets('admin can sign in from the login screen and see the admin tab', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});

      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          if (request.url.path == '/api/auth/login') {
            return http.Response(
              jsonEncode({'access_token': 't', 'token_type': 'bearer', 'user': _user(role: 'admin')}),
              200,
            );
          }
          if (request.url.path == '/api/timetable/events') return http.Response('[]', 200);
          if (request.url.path == '/api/admin/stats') {
            return http.Response(
              jsonEncode({
                'pending_notes': 0,
                'pending_announcements': 0,
                'total_users': 1,
                'active_reports': 0,
                'recent_activity': [],
              }),
              200,
            );
          }
          return http.Response('[]', 200);
        }),
      );
      final auth = AuthState(api);
      await auth.restore();

      await tester.pumpWidget(AcadLinkApp(api: api, auth: auth));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      await tester.enterText(find.byType(TextFormField).at(0), 'sam@uni.edu');
      await tester.enterText(find.byType(TextFormField).at(1), 'correct-horse-1');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Sign in'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(auth.isAdmin, isTrue);
      expect(find.text('Admin'), findsOneWidget);
    });

    testWidgets('login screen fits on a phone-sized viewport', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = ApiClient(baseUrl: 'http://test');
      final auth = AuthState(api);
      await auth.restore();

      await tester.pumpWidget(AcadLinkApp(api: api, auth: auth));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Sign in to carry on.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('admins see the admin tab', (tester) async {
      SharedPreferences.setMockInitialValues({'acadlink.token': 'saved'});
      final api = ApiClient(
        baseUrl: 'http://test',
        client: MockClient((request) async {
          if (request.url.path == '/api/auth/me') return http.Response(jsonEncode(_user(role: 'admin')), 200);
          return http.Response('[]', 200);
        }),
      );
      final auth = AuthState(api);
      await auth.restore();

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(AcadLinkApp(api: api, auth: auth));
      await tester.pumpAndSettle();

      expect(auth.isAdmin, isTrue);
      expect(find.text('Admin'), findsOneWidget);
    });
  });
}
