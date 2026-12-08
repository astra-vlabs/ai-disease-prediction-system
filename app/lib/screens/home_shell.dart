import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../widgets/common.dart';
import 'admin_screen.dart';
import 'dashboard_screen.dart';
import 'patient_home_screen.dart';
import 'patients_screen.dart';
import 'reports_screen.dart';
import 'server_settings_screen.dart';

/// Authenticated shell: role-aware bottom navigation.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final isAdmin = app.user?.isAdmin ?? false;

    final tabs = app.isPatient
        ? <_Tab>[
            _Tab('My Health', Icons.health_and_safety_outlined,
                Icons.health_and_safety, const PatientHomeScreen()),
          ]
        : <_Tab>[
            _Tab('Home', Icons.dashboard_outlined, Icons.dashboard,
                const DashboardScreen()),
            _Tab('Patients', Icons.people_outline, Icons.people,
                const PatientsScreen()),
            _Tab('Reports', Icons.inbox_outlined, Icons.inbox,
                const ReportsScreen()),
            if (isAdmin)
              _Tab('Admin', Icons.admin_panel_settings_outlined,
                  Icons.admin_panel_settings, const AdminScreen()),
          ];
    final index = _index.clamp(0, tabs.length - 1);

    return Scaffold(
      body: Column(
        children: [
          if (!app.online)
            OfflineBanner(
              onRetry: () => app.refreshConnectivity(),
              onSettings: () => ServerSettingsScreen.open(context),
            ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: KeyedSubtree(
                  key: ValueKey(index), child: tabs[index].screen),
            ),
          ),
        ],
      ),
      // A single-section view (patients) needs no bottom navigation.
      bottomNavigationBar: tabs.length < 2
          ? null
          : NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: [
                for (final t in tabs)
                  NavigationDestination(
                      icon: Icon(t.icon),
                      selectedIcon: Icon(t.activeIcon),
                      label: t.label),
              ],
            ),
    );
  }
}

class _Tab {
  final String label;
  final IconData icon, activeIcon;
  final Widget screen;
  _Tab(this.label, this.icon, this.activeIcon, this.screen);
}
