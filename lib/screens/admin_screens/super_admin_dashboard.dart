import 'package:flutter/material.dart';
import '../../models/app_role.dart';
import '../../models/audit_log_record.dart';
import '../../models/user_profile_record.dart';
import '../../services/role_service.dart';
import '../../services/super_admin_service.dart';
import '../../theme/admin_portal_theme.dart';
import '../../theme/palette.dart';
import '../../utils/time_utils.dart';
import '../../widgets/role_dashboard_shell.dart';

typedef _P = AppPalette;

class SuperAdminDashboard extends StatefulWidget {
  const SuperAdminDashboard({super.key});

  @override
  State<SuperAdminDashboard> createState() => _SuperAdminDashboardState();
}

class _SuperAdminDashboardState extends State<SuperAdminDashboard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      RoleService.guardRoute(context, allowedRoles: const [AppRole.superAdmin]);
    });
  }

  @override
  Widget build(BuildContext context) {
    return RoleDashboardShell(
      role: AppRole.superAdmin,
      subtitle: 'System Governance',
      useAdminPortalStyle: true,
      portalContextLabel: 'System Governance',
      navItems: const [
        RoleNavItem(icon: Icons.monitor_heart_rounded, label: 'Activity'),
        RoleNavItem(icon: Icons.build_circle_rounded, label: 'Maintenance'),
        RoleNavItem(icon: Icons.history_rounded, label: 'Audit Log'),
        RoleNavItem(icon: Icons.admin_panel_settings_rounded, label: 'Users'),
        RoleNavItem(icon: Icons.security_rounded, label: 'Security'),
      ],
      pages: const [
        _ActivityTab(),
        _MaintenanceTab(),
        _AuditLogTab(),
        _UserRolesTab(),
        _SecurityTab(),
      ],
    );
  }
}

// ── Activity ──────────────────────────────────────────────────────────

class _SecurityTab extends StatelessWidget {
  const _SecurityTab();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Administrative Security',
                  style: TextStyle(
                    color: AdminPortalTheme.ink,
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Privileged routes require the existing administrative MFA enrollment and challenge flow.',
                  style: TextStyle(color: AdminPortalTheme.muted),
                ),
                const SizedBox(height: 20),
                const _SecurityStatusCard(
                  icon: Icons.verified_user_outlined,
                  title: 'Administrative MFA',
                  detail:
                      'Required by the protected route and role services. Enrollment and challenge remain in the management sign-in flow.',
                  status: 'Enforced by existing flow',
                  available: true,
                ),
                const SizedBox(height: 12),
                const _SecurityStatusCard(
                  icon: Icons.lock_clock_outlined,
                  title: 'MFA recovery review',
                  detail:
                      'Recovery request, verification, and approval RPCs exist, but this dashboard has no authorized request-list/read contract. Recovery cannot be reviewed here.',
                  status: 'Unavailable in dashboard',
                  available: false,
                ),
                const SizedBox(height: 12),
                const _SecurityStatusCard(
                  icon: Icons.no_encryption_outlined,
                  title: 'Recovery execution',
                  detail:
                      'Approval is recorded as execution-disabled. No Auth factor removal or account recovery is performed by this application.',
                  status: 'Disabled',
                  available: false,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SecurityStatusCard extends StatelessWidget {
  const _SecurityStatusCard({
    required this.icon,
    required this.title,
    required this.detail,
    required this.status,
    required this.available,
  });

  final IconData icon;
  final String title;
  final String detail;
  final String status;
  final bool available;

  @override
  Widget build(BuildContext context) {
    final color = available ? const Color(0xFF26735B) : AdminPortalTheme.muted;
    return Container(
      key: Key(
        'super_admin_security_${title.toLowerCase().replaceAll(' ', '_')}',
      ),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AdminPortalTheme.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AdminPortalTheme.blue),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 5),
                Text(
                  detail,
                  style: const TextStyle(color: AdminPortalTheme.muted),
                ),
                const SizedBox(height: 8),
                Text(
                  status,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityTab extends StatefulWidget {
  const _ActivityTab();

  @override
  State<_ActivityTab> createState() => _ActivityTabState();
}

class _ActivityTabState extends State<_ActivityTab> {
  Map<String, int> _roleCounts = {};
  List<AuditLogRecord> _activities = [];
  int _actionsToday = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final counts = await SuperAdminService.getUserStatsByRole();
      final activities = await SuperAdminService.getRecentActivity(limit: 15);
      final today = await SuperAdminService.getActionsTodayCount();
      if (mounted) {
        setState(() {
          _roleCounts = counts;
          _activities = activities;
          _actionsToday = today;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Activity data is unavailable.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Color _roleColor(String? role) => switch (role) {
    'tourist' => _P.blue,
    'establishment' => const Color(0xFF43A047),
    'administrator' => const Color(0xFFFFA726),
    'super_admin' => Colors.redAccent,
    _ => _P.inkSoft,
  };

  String _roleLabel(String? role) => AppRole.fromString(role).label;

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _P.blue));
    }
    if (_error != null) return _LoadFailure(message: _error!, onRetry: _load);

    return RefreshIndicator(
      onRefresh: _load,
      color: _P.blue,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Monitor User Activities',
                  style: TextStyle(
                    color: _P.deepNavy,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 20),
                GridView.count(
                  crossAxisCount: MediaQuery.sizeOf(context).width >= 1200
                      ? 4
                      : 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: MediaQuery.sizeOf(context).width >= 1200
                      ? 1.45
                      : 1.0,
                  children: [
                    DashboardStatCard(
                      title: 'Tourists',
                      value: '${_roleCounts['tourist'] ?? 0}',
                      icon: Icons.person_rounded,
                      accent: _P.blue,
                    ),
                    DashboardStatCard(
                      title: 'Establishments',
                      value: '${_roleCounts['establishment'] ?? 0}',
                      icon: Icons.store_rounded,
                      accent: const Color(0xFF43A047),
                    ),
                    DashboardStatCard(
                      title: 'Administrators',
                      value: '${_roleCounts['administrator'] ?? 0}',
                      icon: Icons.admin_panel_settings_rounded,
                      accent: const Color(0xFFFFA726),
                    ),
                    DashboardStatCard(
                      title: 'Actions Today',
                      value: '$_actionsToday',
                      icon: Icons.bolt_rounded,
                      accent: _P.navy,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const DashboardSectionHeader(title: 'Recent Activity'),
                const SizedBox(height: 12),
                if (_activities.isEmpty)
                  const _EmptyBox(message: 'No activity logged yet.')
                else
                  ..._activities.map((a) {
                    final color = _roleColor(a.userRole);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _P.iceBlue),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: color.withValues(alpha: 0.12),
                            child: Icon(
                              Icons.person_rounded,
                              color: color,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      a.userEmail ?? 'System',
                                      style: const TextStyle(
                                        color: _P.deepNavy,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (a.userRole != null)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: color.withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Text(
                                          _roleLabel(a.userRole),
                                          style: TextStyle(
                                            color: color,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                Text(
                                  a.description,
                                  style: const TextStyle(
                                    color: _P.inkSoft,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            formatTimeAgo(a.createdAt),
                            style: const TextStyle(
                              color: _P.inkSoft,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Maintenance ───────────────────────────────────────────────────────

class _MaintenanceTab extends StatefulWidget {
  const _MaintenanceTab();

  @override
  State<_MaintenanceTab> createState() => _MaintenanceTabState();
}

class _MaintenanceTabState extends State<_MaintenanceTab> {
  bool _maintenanceMode = false;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final mode = await SuperAdminService.getMaintenanceMode();
      if (mounted) setState(() => _maintenanceMode = mode);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Maintenance status is unavailable.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setMaintenanceMode(bool value) async {
    final previous = _maintenanceMode;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await SuperAdminService.setMaintenanceMode(value);
      if (mounted) setState(() => _maintenanceMode = value);
    } catch (_) {
      if (mounted) {
        setState(() {
          _maintenanceMode = previous;
          _error = 'Could not save maintenance status.';
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _P.blue));
    }
    if (_error != null && !_maintenanceMode) {
      return _LoadFailure(message: _error!, onRetry: _load);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_error != null) _InlineError(message: _error!),
              const Text(
                'Perform System Maintenance',
                style: TextStyle(
                  color: _P.deepNavy,
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 24),
              _MaintenanceCard(
                icon: Icons.construction_rounded,
                title: 'Maintenance Mode',
                subtitle:
                    'Temporarily disable tourist access for system updates.',
                trailing: _saving
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Switch(
                        value: _maintenanceMode,
                        activeThumbColor: _P.blue,
                        onChanged: _setMaintenanceMode,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MaintenanceCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;

  const _MaintenanceCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: _P.deepNavy.withValues(alpha: 0.05), blurRadius: 12),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _P.iceBlue,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: _P.blue),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _P.deepNavy,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(color: _P.inkSoft, fontSize: 12),
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}

// ── Audit Log ─────────────────────────────────────────────────────────

class _AuditLogTab extends StatefulWidget {
  const _AuditLogTab();

  @override
  State<_AuditLogTab> createState() => _AuditLogTabState();
}

class _AuditLogTabState extends State<_AuditLogTab> {
  List<AuditLogRecord> _logs = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final logs = await SuperAdminService.getAuditLogs();
      if (mounted) setState(() => _logs = logs);
    } catch (_) {
      if (mounted) setState(() => _error = 'Audit log is unavailable.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Color _typeColor(String type) => switch (type) {
    'LOGIN' => _P.blue,
    'UPDATE' => const Color(0xFFFFA726),
    'VERIFY' => const Color(0xFF43A047),
    'PAYMENT' => _P.navy,
    'MAINT' => Colors.purple,
    'ROLE' => Colors.redAccent,
    'BOOKING' => _P.skyBlue,
    _ => _P.inkSoft,
  };

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _P.blue));
    }
    if (_error != null) return _LoadFailure(message: _error!, onRetry: _load);

    return RefreshIndicator(
      onRefresh: _load,
      color: _P.blue,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'View Audit Log',
                  style: TextStyle(
                    color: _P.deepNavy,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 20),
                if (_logs.isEmpty)
                  const _EmptyBox(message: 'No audit entries yet.')
                else
                  ..._logs.map((log) {
                    final color = _typeColor(log.actionType);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _P.iceBlue),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              log.actionType,
                              style: TextStyle(
                                color: color,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  log.description,
                                  style: const TextStyle(
                                    color: _P.deepNavy,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  '${log.userEmail ?? 'system'} · ${formatDateTime(log.createdAt)}',
                                  style: const TextStyle(
                                    color: _P.inkSoft,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── User Roles ────────────────────────────────────────────────────────

class _UserRolesTab extends StatefulWidget {
  const _UserRolesTab();

  @override
  State<_UserRolesTab> createState() => _UserRolesTabState();
}

class _UserRolesTabState extends State<_UserRolesTab> {
  List<UserProfileRecord> _users = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final users = await SuperAdminService.getAllUsers();
      if (mounted) setState(() => _users = users);
    } catch (_) {
      if (mounted) setState(() => _error = 'User records are unavailable.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeRole(UserProfileRecord user) async {
    if (user.role == AppRole.superAdmin.value) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'SuperAdmin changes require controlled database-owner action.',
          ),
        ),
      );
      return;
    }
    final selected = await showModalBottomSheet<AppRole>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: AppRole.values
              .where((role) => role != AppRole.superAdmin)
              .map((role) {
                return ListTile(
                  leading: Icon(Icons.badge_rounded, color: _roleColor(role)),
                  title: Text(role.label),
                  onTap: () => Navigator.pop(ctx, role),
                );
              })
              .toList(),
        ),
      ),
    );

    if (!mounted || selected == null) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => _RoleChangeReasonDialog(),
    );
    if (!mounted || reason == null || reason.trim().isEmpty) return;
    try {
      await SuperAdminService.updateUserRole(user.id, selected, reason: reason);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Role change recorded.')));
        await _load();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Role change was not applied.')),
        );
      }
    }
  }

  Color _roleColor(AppRole role) => switch (role) {
    AppRole.tourist => _P.blue,
    AppRole.establishmentOwner => const Color(0xFF43A047),
    AppRole.administrator => const Color(0xFFFFA726),
    AppRole.superAdmin => Colors.redAccent,
  };

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _P.blue));
    }
    if (_error != null) return _LoadFailure(message: _error!, onRetry: _load);

    return RefreshIndicator(
      onRefresh: _load,
      color: _P.blue,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Manage User Roles',
                  style: TextStyle(
                    color: _P.deepNavy,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Assign Tourist, Establishment Owner, or Tourism Administrator with a recorded reason. Super Administrator accounts are protected.',
                  style: TextStyle(color: _P.inkSoft, fontSize: 14),
                ),
                const SizedBox(height: 20),
                if (_users.isEmpty)
                  const _EmptyBox(message: 'No users in profiles table.')
                else
                  ..._users.map((u) {
                    final role = AppRole.fromString(u.role);
                    final color = _roleColor(role);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: color.withValues(alpha: 0.12),
                            child: Icon(
                              Icons.person_rounded,
                              color: color,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  u.displayName ?? u.email ?? 'User',
                                  style: const TextStyle(
                                    color: _P.deepNavy,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  u.email ?? '',
                                  style: const TextStyle(
                                    color: _P.inkSoft,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              role.label,
                              style: TextStyle(
                                color: color,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: role == AppRole.superAdmin
                                ? 'Super Administrator changes require controlled project-owner action'
                                : 'Change role',
                            icon: const Icon(
                              Icons.edit_rounded,
                              color: _P.inkSoft,
                              size: 20,
                            ),
                            onPressed: role == AppRole.superAdmin
                                ? null
                                : () => _changeRole(u),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyBox extends StatelessWidget {
  final String message;
  const _EmptyBox({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(color: _P.inkSoft),
      ),
    );
  }
}

class _RoleChangeReasonDialog extends StatefulWidget {
  const _RoleChangeReasonDialog();

  @override
  State<_RoleChangeReasonDialog> createState() =>
      _RoleChangeReasonDialogState();
}

class _RoleChangeReasonDialogState extends State<_RoleChangeReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Record role-change reason'),
      content: TextField(
        key: const Key('super_admin_role_change_reason'),
        controller: _controller,
        autofocus: true,
        maxLines: 3,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(labelText: 'Reason (required)'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('super_admin_role_change_continue'),
          onPressed: _controller.text.trim().isEmpty
              ? null
              : () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Continue'),
        ),
      ],
    );
  }
}

class _LoadFailure extends StatelessWidget {
  const _LoadFailure({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, color: AdminPortalTheme.muted),
            const SizedBox(height: 10),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(message, style: const TextStyle(color: Color(0xFF8B4B00))),
    );
  }
}
