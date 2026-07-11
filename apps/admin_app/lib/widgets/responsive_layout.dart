import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/auth_provider.dart';

class ResponsiveLayout extends StatelessWidget {
  final Widget child;

  const ResponsiveLayout({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 800;

    return Scaffold(
      appBar: isDesktop
          ? null
          : AppBar(
              title: const Text('Admin Console'),
            ),
      drawer: isDesktop ? null : const _AdminDrawer(),
      body: Row(
        children: [
          if (isDesktop) const SizedBox(width: 250, child: _AdminDrawer()),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _AdminDrawer extends StatelessWidget {
  const _AdminDrawer();

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final auth = context.watch<AuthProvider>();

    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: BoxDecoration(
              color: Theme.of(context).primaryColor,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'PulseDesk Admin',
                  style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Text(
                  auth.staffName ?? 'Admin User',
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
                Text(
                  auth.role ?? '',
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
          _NavItem(title: 'Overview', icon: Icons.dashboard, path: '/', current: location),
          _NavItem(title: 'Branches', icon: Icons.store, path: '/branches', current: location),
          _NavItem(title: 'Departments', icon: Icons.account_tree, path: '/departments', current: location),
          _NavItem(title: 'Facilities', icon: Icons.meeting_room, path: '/facilities', current: location),
          _NavItem(title: 'Fleet Management', icon: Icons.local_shipping, path: '/fleet', current: location),
          _NavItem(title: 'Dispatch Console', icon: Icons.emergency, path: '/dispatch', current: location),
          _NavItem(title: 'Queue Display', icon: Icons.confirmation_number, path: '/queue', current: location),
          _NavItem(title: 'Staff & Invites', icon: Icons.people, path: '/staff', current: location),
          _NavItem(title: 'Role Templates', icon: Icons.security, path: '/roles', current: location),
          _NavItem(title: 'Attendance & Shifts', icon: Icons.schedule, path: '/attendance', current: location),
          _NavItem(title: 'Master Data', icon: Icons.category, path: '/master-data', current: location),
          _NavItem(title: 'Audit Console', icon: Icons.list_alt, path: '/audit', current: location),
          _NavItem(title: 'Compliance', icon: Icons.gavel, path: '/compliance', current: location),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Logout'),
            onTap: () {
              context.read<AuthProvider>().logout();
            },
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final String title;
  final IconData icon;
  final String path;
  final String current;

  const _NavItem({
    required this.title,
    required this.icon,
    required this.path,
    required this.current,
  });

  @override
  Widget build(BuildContext context) {
    final selected = current == path;
    return ListTile(
      leading: Icon(icon, color: selected ? Theme.of(context).primaryColor : null),
      title: Text(
        title,
        style: TextStyle(
          color: selected ? Theme.of(context).primaryColor : null,
          fontWeight: selected ? FontWeight.bold : null,
        ),
      ),
      selected: selected,
      onTap: () {
        context.go(path);
        // Close drawer on mobile
        if (Scaffold.of(context).hasDrawer && Scaffold.of(context).isDrawerOpen) {
          Navigator.of(context).pop();
        }
      },
    );
  }
}
