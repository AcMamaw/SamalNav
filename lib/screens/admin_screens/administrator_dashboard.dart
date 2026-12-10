import 'package:flutter/material.dart';
import '../../models/app_role.dart';
import '../../models/destination_record.dart';
import '../../models/location_verification.dart';
import '../../services/administrator_service.dart';
import '../../services/role_service.dart';
import '../../theme/admin_portal_theme.dart';
import '../../theme/palette.dart';
import '../../widgets/admin_portal_shell.dart';
import '../../widgets/role_dashboard_shell.dart';

typedef _P = AppPalette;

class AdministratorDashboard extends StatefulWidget {
  const AdministratorDashboard({
    super.key,
    this.includeReports = true,
    this.webPortal = false,
  });

  final bool includeReports;
  final bool webPortal;

  @override
  State<AdministratorDashboard> createState() => _AdministratorDashboardState();
}

class _AdministratorDashboardState extends State<AdministratorDashboard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      RoleService.guardRoute(
        context,
        allowedRoles: const [AppRole.administrator, AppRole.superAdmin],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final navItems = [
      const RoleNavItem(icon: Icons.place_rounded, label: 'Destinations'),
      const RoleNavItem(icon: Icons.verified_rounded, label: 'Verify Locations'),
      if (widget.includeReports)
        const RoleNavItem(icon: Icons.analytics_rounded, label: 'Reports'),
    ];
    final pages = [
      _DestinationsTab(webPortal: widget.webPortal),
      _VerifyLocationsTab(webPortal: widget.webPortal),
      if (widget.includeReports) const _ReportsTab(),
    ];
    if (widget.webPortal) {
      return AdminPortalShell(navItems: navItems, pages: pages);
    }
    return RoleDashboardShell(
      role: AppRole.administrator,
      subtitle: 'Tourism Office Control Panel',
      navItems: navItems,
      pages: pages,
    );
  }
}

class _PortalSectionBanner extends StatelessWidget {
  const _PortalSectionBanner({
    required this.title,
    required this.description,
    this.activeCount = 0,
    this.totalCount,
  });

  final String title;
  final String description;
  final int activeCount;
  final int? totalCount;

  @override
  Widget build(BuildContext context) {
    final total = totalCount;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: AdminPortalTheme.gradient,
        borderRadius: BorderRadius.circular(24),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      description,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
              if (total != null && total > 0 && constraints.maxWidth >= 425) ...[
                const SizedBox(width: 24),
                Semantics(
                  label: '$activeCount of $total destinations active',
                  excludeSemantics: true,
                  child: SizedBox.square(
                    dimension: 92,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: Color(0xFF224A9C),
                        shape: BoxShape.circle,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox.square(
                            dimension: 76,
                            child: CircularProgressIndicator(
                              value: activeCount / total,
                              strokeWidth: 6,
                              color: const Color(0xFFB1EAC9),
                              backgroundColor: const Color(0xFF4D71BE),
                            ),
                          ),
                          Text(
                            '$activeCount / $total',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

// ── Destinations ──────────────────────────────────────────────────────

class _DestinationsTab extends StatefulWidget {
  const _DestinationsTab({required this.webPortal});

  final bool webPortal;

  @override
  State<_DestinationsTab> createState() => _DestinationsTabState();
}

class _DestinationsTabState extends State<_DestinationsTab> {
  List<DestinationRecord> _destinations = [];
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
      final data = await AdministratorService.getDestinations();
      if (mounted) setState(() => _destinations = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(DestinationRecord dest, bool val) async {
    await AdministratorService.setDestinationActive(dest.id, val);
    setState(() {
      _destinations = _destinations.map((d) {
        if (d.id == dest.id) {
          return DestinationRecord(
            id: d.id,
            name: d.name,
            location: d.location,
            lat: d.lat,
            lng: d.lng,
            categoryId: d.categoryId,
            category: d.category,
            rating: d.rating,
            ratingDataState: d.ratingDataState,
            ratingVerification: d.ratingVerification,
            ratingSource: d.ratingSource,
            ratingRetrievedAt: d.ratingRetrievedAt,
            ratingFreshUntil: d.ratingFreshUntil,
            status: val ? 'active' : 'inactive',
            isVerified: d.isVerified,
            description: d.description,
            rawEntranceFee: d.rawEntranceFee,
            averageStayMinutes: d.averageStayMinutes,
            imageUrl: d.imageUrl,
            imageUrls: d.imageUrls,
            ownerName: d.ownerName,
            operatingHours: d.operatingHours,
            source: d.source,
            hasUsableCoordinates: d.hasUsableCoordinates,
            hasUsableVisitDuration: d.hasUsableVisitDuration,
          );
        }
        return d;
      }).toList();
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${dest.name} is now ${val ? 'active' : 'inactive'}'),
          backgroundColor: val ? const Color(0xFF43A047) : Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _P.blue));
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: const TextStyle(color: Colors.redAccent)),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }

    final activeCount = _destinations.where((d) => d.isActive).length;
    final activeCard = DashboardStatCard(
      title: 'Active',
      value: '$activeCount',
      icon: Icons.check_circle_rounded,
      accent: const Color(0xFF43A047),
    );
    final inactiveCard = DashboardStatCard(
      title: 'Inactive',
      value: '${_destinations.length - activeCount}',
      icon: Icons.block_rounded,
      accent: Colors.redAccent,
    );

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
                if (widget.webPortal)
                  _PortalSectionBanner(
                    title: 'Destinations',
                    description:
                        'Manage the places featured in tourist recommendations.',
                    activeCount: activeCount,
                    totalCount: _destinations.length,
                  )
                else
                  const Text(
                    'Control Active / Inactive Destinations',
                    style: TextStyle(
                      color: _P.deepNavy,
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                const SizedBox(height: 20),
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (widget.webPortal && constraints.maxWidth < 360) {
                      return Column(
                        children: [
                          activeCard,
                          const SizedBox(height: 12),
                          inactiveCard,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: activeCard),
                        const SizedBox(width: 12),
                        Expanded(child: inactiveCard),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
                const DashboardSectionHeader(title: 'All Destinations'),
                const SizedBox(height: 12),
                ..._destinations.map(
                  (dest) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: dest.isActive
                            ? const Color(0xFF43A047).withValues(alpha: 0.3)
                            : Colors.redAccent.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          dest.isActive
                              ? Icons.place_rounded
                              : Icons.place_outlined,
                          color: dest.isActive ? _P.blue : _P.inkSoft,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                dest.name,
                                style: const TextStyle(
                                  color: _P.deepNavy,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${dest.category} · ${dest.location}',
                                style: const TextStyle(
                                  color: _P.inkSoft,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: dest.isActive,
                          activeThumbColor: _P.blue,
                          onChanged: (val) => _toggle(dest, val),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Verify Locations ──────────────────────────────────────────────────

class _VerifyLocationsTab extends StatefulWidget {
  const _VerifyLocationsTab({required this.webPortal});

  final bool webPortal;

  @override
  State<_VerifyLocationsTab> createState() => _VerifyLocationsTabState();
}

class _VerifyLocationsTabState extends State<_VerifyLocationsTab> {
  List<LocationVerification> _pending = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await AdministratorService.getPendingVerifications();
      if (mounted) setState(() => _pending = data);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _P.blue));
    }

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
                if (widget.webPortal)
                  _PortalSectionBanner(
                    title: 'Verify locations',
                    description: '${_pending.length} pending for review',
                  )
                else
                  const Text(
                    'Verify Location Information',
                    style: TextStyle(
                      color: _P.deepNavy,
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                const SizedBox(height: 20),
                if (_pending.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(40),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Text(
                      'All locations verified ✓',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _P.inkSoft, fontSize: 16),
                    ),
                  )
                else
                  ..._pending.map(
                    (loc) => Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: _P.deepNavy.withValues(alpha: 0.05),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            loc.name,
                            style: const TextStyle(
                              color: _P.deepNavy,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${loc.address} · ${loc.category}',
                            style: const TextStyle(
                              color: _P.inkSoft,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            '${loc.lat}, ${loc.lng}',
                            style: const TextStyle(
                              color: _P.inkSoft,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    await AdministratorService.rejectVerification(
                                      loc,
                                    );
                                    _load();
                                  },
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Reject'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.redAccent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () async {
                                    await AdministratorService.approveVerification(
                                      loc,
                                    );
                                    _load();
                                  },
                                  icon: const Icon(
                                    Icons.check_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Verify'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF43A047),
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Reports ───────────────────────────────────────────────────────────

class _ReportsTab extends StatefulWidget {
  const _ReportsTab();

  @override
  State<_ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<_ReportsTab> {
  Map<String, int> _stats = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final stats = await AdministratorService.getReportStats();
      if (mounted) setState(() => _stats = stats);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _P.blue));
    }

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
                  'Tourism Reports',
                  style: TextStyle(
                    color: _P.deepNavy,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 20),
                GridView.count(
                  crossAxisCount: MediaQuery.of(context).size.width > 500
                      ? 2
                      : 1,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.6,
                  children: [
                    DashboardStatCard(
                      title: 'Total Bookings',
                      value: '${_stats['totalVisits'] ?? 0}',
                      icon: Icons.people_rounded,
                      accent: _P.blue,
                    ),
                    DashboardStatCard(
                      title: 'Verified Establishments',
                      value: '${_stats['verifiedEstablishments'] ?? 0}',
                      icon: Icons.store_rounded,
                      accent: const Color(0xFF43A047),
                    ),
                    DashboardStatCard(
                      title: 'Pending Verifications',
                      value: '${_stats['pendingVerifications'] ?? 0}',
                      icon: Icons.pending_actions_rounded,
                      accent: const Color(0xFFFFA726),
                    ),
                    DashboardStatCard(
                      title: 'Inactive Destinations',
                      value: '${_stats['inactiveDestinations'] ?? 0}',
                      icon: Icons.block_rounded,
                      accent: Colors.redAccent,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
