import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'screens/admin_screen.dart';
import 'screens/announcements_screen.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'screens/notes_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/report_screen.dart';
import 'screens/timetable_screen.dart';
import 'services/auth_state.dart';

GoRouter buildRouter(AuthState auth) {
  return GoRouter(
    initialLocation: '/timetable',
    refreshListenable: auth,
    redirect: (context, state) {
      final path = state.matchedLocation;
      switch (auth.status) {
        case AuthStatus.loading:
          return path == '/splash' ? null : '/splash';
        case AuthStatus.signedOut:
          return path == '/login' ? null : '/login';
        case AuthStatus.signedIn:
          if (path == '/login' || path == '/splash') return '/timetable';
          if (path.startsWith('/admin') && !auth.isAdmin) return '/timetable';
          return null;
      }
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      ShellRoute(
        builder: (context, state, child) => HomeShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: '/timetable', builder: (_, _) => const TimetableScreen()),
          GoRoute(path: '/notes', builder: (_, _) => const NotesScreen()),
          GoRoute(path: '/announcements', builder: (_, _) => const AnnouncementsScreen()),
          GoRoute(path: '/report', builder: (_, _) => const ReportScreen()),
          GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
          GoRoute(path: '/admin', builder: (_, _) => const AdminScreen()),
        ],
      ),
    ],
  );
}