import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'auth_provider.dart';
import '../screens/login_screen.dart';
import '../screens/dashboard_screen.dart';
import '../screens/branches_screen.dart';
import '../screens/departments_screen.dart';
import '../screens/facilities_screen.dart';
import '../screens/staff_screen.dart';
import '../screens/role_templates_screen.dart';
import '../screens/attendance_screen.dart';
import '../screens/master_data_screen.dart';
import '../screens/audit_console_screen.dart';
import '../screens/compliance_screen.dart';
import '../screens/fleet_management_screen.dart';
import '../screens/dispatch_console_screen.dart';
import '../screens/queue_display_screen.dart';
import '../widgets/responsive_layout.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> _shellNavigatorKey = GlobalKey<NavigatorState>();

GoRouter createRouter(AuthProvider authProvider) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: authProvider,
    redirect: (context, state) {
      final isAuthenticated = authProvider.isAuthenticated;
      final isLoginRoute = state.matchedLocation == '/login';

      if (!isAuthenticated && !isLoginRoute) {
        return '/login';
      }
      if (isAuthenticated && isLoginRoute) {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) {
          return ResponsiveLayout(child: child);
        },
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: '/branches',
            builder: (context, state) => const BranchesScreen(),
          ),
          GoRoute(
            path: '/departments',
            builder: (context, state) => const DepartmentsScreen(),
          ),
          GoRoute(
            path: '/facilities',
            builder: (context, state) => const FacilitiesScreen(),
          ),
          GoRoute(
            path: '/staff',
            builder: (context, state) => const StaffScreen(),
          ),
          GoRoute(
            path: '/roles',
            builder: (context, state) => const RoleTemplatesScreen(),
          ),
          GoRoute(
            path: '/attendance',
            builder: (context, state) => const AttendanceScreen(),
          ),
          GoRoute(
            path: '/fleet',
            builder: (context, state) => const FleetManagementScreen(),
          ),
          GoRoute(
            path: '/dispatch',
            builder: (context, state) => const DispatchConsoleScreen(),
          ),
          GoRoute(
            path: '/queue',
            builder: (context, state) => const QueueDisplayScreen(),
          ),
          GoRoute(
            path: '/master-data',
            builder: (context, state) => const MasterDataScreen(),
          ),
          GoRoute(
            path: '/audit',
            builder: (context, state) => const AuditConsoleScreen(),
          ),
          GoRoute(
            path: '/compliance',
            builder: (context, state) => const ComplianceScreen(),
          ),
        ],
      ),
    ],
  );
}
