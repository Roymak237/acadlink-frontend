import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../services/auth_state.dart';

class _Destination {
  const _Destination(this.path, this.label, this.icon, this.selectedIcon);

  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const _studentDestinations = [
  _Destination('/timetable', 'Timetable', Icons.calendar_month_outlined, Icons.calendar_month),
  _Destination('/notes', 'Notes', Icons.description_outlined, Icons.description),
  _Destination('/announcements', 'Announcements', Icons.campaign_outlined, Icons.campaign),
  _Destination('/report', 'Report', Icons.flag_outlined, Icons.flag),
  _Destination('/profile', 'Profile', Icons.person_outline, Icons.person),
];

const _adminDestination = _Destination('/admin', 'Admin', Icons.admin_panel_settings_outlined, Icons.admin_panel_settings);

class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final destinations = [..._studentDestinations, if (auth.isAdmin) _adminDestination];
    final index = destinations.indexWhere((d) => location.startsWith(d.path));
    final selected = index < 0 ? 0 : index;
    final wide = MediaQuery.sizeOf(context).width >= 800;

    void go(int i) => context.go(destinations[i].path);

    final appBar = AppBar(
      title: Text(destinations[selected].label),
      actions: [
        PopupMenuButton<String>(
          tooltip: 'Account',
          icon: CircleAvatar(
            radius: 16,
            child: Text(_initials(auth.user?.name ?? '?')),
          ),
          itemBuilder: (context) => [
            PopupMenuItem(
              enabled: false,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(auth.user?.name ?? ''),
                subtitle: Text('${auth.user?.email ?? ''}\n${auth.isAdmin ? 'Administrator' : 'Student'}'),
              ),
            ),
            const PopupMenuDivider(),
            const PopupMenuItem(
                value: 'profile', child: ListTile(leading: Icon(Icons.person), title: Text('My profile'))),
            const PopupMenuItem(value: 'logout', child: ListTile(leading: Icon(Icons.logout), title: Text('Sign out'))),
          ],
          onSelected: (value) {
            if (value == 'logout') context.read<AuthState>().signOut();
            if (value == 'profile') context.go('/profile');
          },
        ),
        const SizedBox(width: 8),
      ],
    );

    if (wide) {
      return Scaffold(
        appBar: appBar,
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: selected,
              onDestinationSelected: go,
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final d in destinations)
                  NavigationRailDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon), label: Text(d.label)),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: child),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: appBar,
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected,
        onDestinationSelected: go,
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        destinations: [
          for (final d in destinations)
            NavigationDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selectedIcon), label: d.label),
        ],
      ),
    );
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }
}
