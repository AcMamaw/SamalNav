import 'package:flutter/material.dart';

import '../services/role_service.dart';
import '../theme/admin_portal_theme.dart';
import 'role_dashboard_shell.dart';

class AdminPortalShell extends StatefulWidget {
  const AdminPortalShell({
    super.key,
    required this.navItems,
    required this.pages,
  });

  final List<RoleNavItem> navItems;
  final List<Widget> pages;

  @override
  State<AdminPortalShell> createState() => _AdminPortalShellState();
}

class _AdminPortalShellState extends State<AdminPortalShell> {
  int _index = 0;
  bool _signingOut = false;

  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    try {
      await RoleService.signOutAndGoLanding(context);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not sign out. Please try again.')),
      );
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final useRail = width >= 700;
    final expanded = width >= 1040;

    return Scaffold(
      backgroundColor: AdminPortalTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AdminPortalTheme.ink,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: 72,
        title: const Row(
          children: [
            _PortalMark(),
            SizedBox(width: 12),
            Flexible(
              child: Text(
                'Samal Nav',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        actions: [
          if (expanded)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Center(child: Text('Tourism Office')),
            ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: _signingOut ? null : _signOut,
            icon: _signingOut
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.logout_rounded),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Row(
        children: [
          if (useRail)
            NavigationRail(
              backgroundColor: Colors.white,
              extended: expanded,
              minExtendedWidth: 220,
              selectedIndex: _index,
              onDestinationSelected: (index) => setState(() => _index = index),
              indicatorColor: const Color(0xFFDCEBFF),
              leading: const SizedBox(height: 12),
              destinations: [
                for (final item in widget.navItems)
                  NavigationRailDestination(
                    icon: Icon(item.icon, semanticLabel: item.label),
                    label: Text(item.label),
                  ),
              ],
            ),
          Expanded(
            child: IndexedStack(index: _index, children: widget.pages),
          ),
        ],
      ),
      bottomNavigationBar: useRail
          ? null
          : NavigationBar(
              backgroundColor: Colors.white,
              indicatorColor: const Color(0xFFDCEBFF),
              selectedIndex: _index,
              onDestinationSelected: (index) => setState(() => _index = index),
              destinations: [
                for (final item in widget.navItems)
                  NavigationDestination(
                    icon: Icon(item.icon),
                    label: item.label,
                  ),
              ],
            ),
    );
  }
}

class _PortalMark extends StatelessWidget {
  const _PortalMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        gradient: AdminPortalTheme.gradient,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Icon(Icons.explore_rounded, color: Colors.white, size: 23),
    );
  }
}
