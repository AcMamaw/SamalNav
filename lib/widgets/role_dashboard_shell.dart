import 'package:flutter/material.dart';
import '../models/app_role.dart';
import '../services/role_service.dart';
import '../theme/admin_portal_theme.dart';
import '../theme/palette.dart';

typedef _P = AppPalette;

/// Shared shell for Establishment, Administrator, and Super Admin dashboards.
class RoleDashboardShell extends StatefulWidget {
  final AppRole role;
  final List<RoleNavItem> navItems;
  final List<Widget> pages;
  final String subtitle;
  final Widget? headerControl;
  final bool useAdminPortalStyle;
  final String? portalContextLabel;

  const RoleDashboardShell({
    super.key,
    required this.role,
    required this.navItems,
    required this.pages,
    required this.subtitle,
    this.headerControl,
    this.useAdminPortalStyle = false,
    this.portalContextLabel,
  });

  @override
  State<RoleDashboardShell> createState() => _RoleDashboardShellState();
}

class RoleNavItem {
  final IconData icon;
  final String label;

  const RoleNavItem({required this.icon, required this.label});
}

class _RoleDashboardShellState extends State<RoleDashboardShell> {
  int _selectedIndex = 0;
  bool _isSigningOut = false;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 720;
    final useRail = widget.useAdminPortalStyle && width >= 700;
    final expandedRail = widget.useAdminPortalStyle && width >= 1040;

    final scaffold = Scaffold(
      backgroundColor: widget.useAdminPortalStyle
          ? AdminPortalTheme.background
          : const Color(0xFFF4F7FC),
      appBar: AppBar(
        backgroundColor: widget.useAdminPortalStyle
            ? Colors.white
            : _P.deepNavy,
        foregroundColor: widget.useAdminPortalStyle
            ? AdminPortalTheme.ink
            : Colors.white,
        surfaceTintColor: widget.useAdminPortalStyle
            ? Colors.transparent
            : null,
        toolbarHeight: widget.useAdminPortalStyle ? 72 : null,
        elevation: widget.useAdminPortalStyle ? 0 : null,
        title: Row(
          children: [
            Container(
              width: widget.useAdminPortalStyle ? 42 : null,
              height: widget.useAdminPortalStyle ? 42 : null,
              padding: widget.useAdminPortalStyle
                  ? const EdgeInsets.all(8)
                  : const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: widget.useAdminPortalStyle
                    ? AdminPortalTheme.blue
                    : Colors.white.withValues(alpha: 0.12),
                gradient: widget.useAdminPortalStyle
                    ? AdminPortalTheme.gradient
                    : null,
                borderRadius: BorderRadius.circular(
                  widget.useAdminPortalStyle ? 14 : 10,
                ),
              ),
              child: Icon(
                widget.useAdminPortalStyle
                    ? Icons.explore_rounded
                    : Icons.navigation_rounded,
                size: widget.useAdminPortalStyle ? 23 : 18,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.useAdminPortalStyle ? 'SAMAL NAV' : 'SamalNav',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    widget.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: widget.useAdminPortalStyle
                          ? AdminPortalTheme.muted
                          : Colors.white.withValues(alpha: 0.65),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (widget.headerControl != null) widget.headerControl!,
          if (expandedRail)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: Text(widget.portalContextLabel ?? 'Tourism Office'),
              ),
            ),
          if (!widget.useAdminPortalStyle || width >= 420)
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: widget.useAdminPortalStyle
                    ? const Color(0xFFEAF1FC)
                    : Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: widget.useAdminPortalStyle
                      ? AdminPortalTheme.border
                      : Colors.white.withValues(alpha: 0.2),
                ),
              ),
              child: Text(
                widget.role.label,
                style: TextStyle(
                  color: widget.useAdminPortalStyle
                      ? AdminPortalTheme.ink
                      : Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: _isSigningOut
                ? null
                : () async {
                    setState(() => _isSigningOut = true);
                    await RoleService.signOutAndGoLanding(context);
                  },
            icon: _isSigningOut
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: widget.useAdminPortalStyle
                          ? AdminPortalTheme.ink
                          : Colors.white,
                    ),
                  )
                : const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: Row(
        children: [
          if (useRail)
            NavigationRail(
              backgroundColor: Colors.white,
              extended: expandedRail,
              minExtendedWidth: 220,
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) =>
                  setState(() => _selectedIndex = index),
              indicatorColor: const Color(0xFFDCEBFF),
              leading: const SizedBox(height: 12),
              destinations: [
                for (final item in widget.navItems)
                  NavigationRailDestination(
                    icon: Icon(item.icon, semanticLabel: item.label),
                    label: Text(item.label),
                  ),
              ],
            )
          else if (isWide)
            _buildSideNav(),
          Expanded(
            child: IndexedStack(index: _selectedIndex, children: widget.pages),
          ),
        ],
      ),
      bottomNavigationBar: (isWide && !widget.useAdminPortalStyle) || useRail
          ? null
          : NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (i) => setState(() => _selectedIndex = i),
              destinations: widget.navItems
                  .map(
                    (item) => NavigationDestination(
                      icon: Icon(item.icon),
                      label: item.label,
                    ),
                  )
                  .toList(),
            ),
    );
    return widget.useAdminPortalStyle
        ? Theme(data: AdminPortalTheme.lightTheme, child: scaffold)
        : scaffold;
  }

  Widget _buildSideNav() {
    return Container(
      width: 220,
      color: Colors.white,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: List.generate(widget.navItems.length, (i) {
          final item = widget.navItems[i];
          final selected = _selectedIndex == i;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Material(
              color: selected ? _P.iceBlue : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() => _selectedIndex = i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        item.icon,
                        color: selected ? _P.blue : _P.inkSoft,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          item.label,
                          style: TextStyle(
                            color: selected ? _P.deepNavy : _P.inkSoft,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// Reusable stat card for management dashboards.
class DashboardStatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color accent;

  const DashboardStatCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: _P.deepNavy.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: accent, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _P.inkSoft,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    color: _P.deepNavy,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Section header inside dashboard pages.
class DashboardSectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const DashboardSectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: _P.deepNavy,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(onPressed: onAction, child: Text(actionLabel!)),
      ],
    );
  }
}
