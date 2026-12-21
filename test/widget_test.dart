import 'dart:convert';

import 'package:acadlink/main.dart';
import 'package:acadlink/models.dart';
import 'package:acadlink/screens/admin_screen.dart';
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
