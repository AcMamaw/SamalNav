import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/app_role.dart';
import '../../models/destination_record.dart';
import '../../models/location_verification.dart';
import '../../models/itinerary_draft.dart';
import '../../services/administrator_service.dart';
import '../../services/role_service.dart';
import '../../services/tourism_circuit_repository.dart';
import '../../theme/palette.dart';
import '../../widgets/role_dashboard_shell.dart';
import 'tourism_circuit_management_page.dart';
import 'establishment_owner_applications_page.dart';

typedef _P = AppPalette;

Future<String?> _requestSecurityReason(
  BuildContext context,
  String title,
) async {
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLines: 3,
        decoration: const InputDecoration(labelText: 'Reason (required)'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final value = controller.text.trim();
            if (value.isNotEmpty) Navigator.pop(dialogContext, value);
          },
          child: const Text('Continue'),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}

class AdministratorDashboard extends StatefulWidget {
  const AdministratorDashboard({super.key});

  @override
  State<AdministratorDashboard> createState() => _AdministratorDashboardState();
}

class _AdministratorDashboardState extends State<AdministratorDashboard> {
  List<DestinationRecord> _directory = const [];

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
    final userId = Supabase.instance.client.auth.currentUser?.id ?? '';
    return RoleDashboardShell(
      role: AppRole.administrator,
      subtitle: 'Tourism Office Control Panel',
      useAdminPortalStyle: true,
      navItems: const [
        RoleNavItem(icon: Icons.analytics_rounded, label: 'Overview'),
        RoleNavItem(icon: Icons.place_rounded, label: 'Destinations'),
        RoleNavItem(icon: Icons.verified_rounded, label: 'Verify Locations'),
        RoleNavItem(icon: Icons.alt_route, label: 'Tourism Circuits'),
        RoleNavItem(
          icon: Icons.store_mall_directory_outlined,
          label: 'Owner Applications',
        ),
      ],
      pages: [
        const _ReportsTab(),
        _DestinationsTab(
          onDirectoryLoaded: (items) {
            if (!mounted) return;
            InMemoryTourismCircuitRepository.registerSharedDestinationIds(
              items
                  .where(
                    (item) =>
                        item.source == DestinationRecordSource.database &&
                        item.isActive &&
                        item.isVerified &&
                        isUuid(item.id),
                  )
                  .map((item) => item.id),
            );
            setState(() => _directory = items);
          },
        ),
        const _VerifyLocationsTab(),
        TourismCircuitManagementPage(
          repository: InMemoryTourismCircuitRepository.shared,
          destinations: _directory,
          actor: CircuitManagementActor(
            userId: userId,
            role: AppRole.administrator,
          ),
        ),
        const EstablishmentOwnerApplicationsPage(),
      ],
    );
  }
}

class _UnavailableManagementCard extends StatelessWidget {
  const _UnavailableManagementCard({
    super.key,
    required this.title,
    required this.message,
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.info_outline_rounded),
      title: Text(title),
      subtitle: Text(message),
      trailing: const Text('Unavailable'),
    ),
  );
}

// ── Destinations ──────────────────────────────────────────────────────

class _DestinationsTab extends StatefulWidget {
  final ValueChanged<List<DestinationRecord>> onDirectoryLoaded;

  const _DestinationsTab({required this.onDirectoryLoaded});

  @override
  State<_DestinationsTab> createState() => _DestinationsTabState();
}

class _DestinationsTabState extends State<_DestinationsTab> {
  List<DestinationRecord> _destinations = [];
  bool _loading = true;
  String? _error;
  String _search = '';
  bool? _activeFilter;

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
      if (mounted) {
        setState(() => _destinations = data);
        widget.onDirectoryLoaded(data);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(DestinationRecord dest, bool val) async {
    final reason = await _requestSecurityReason(
      context,
      'Record destination status reason',
    );
    if (reason == null || reason.isEmpty) return;
    await AdministratorService.setDestinationActive(
      dest.id,
      val,
      reason: reason,
    );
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
    final query = _search.trim().toLowerCase();
    final visibleDestinations = _destinations.where((destination) {
      final matchesQuery =
          query.isEmpty ||
          destination.name.toLowerCase().contains(query) ||
          destination.location.toLowerCase().contains(query) ||
          destination.category.toLowerCase().contains(query);
      final matchesStatus =
          _activeFilter == null || destination.isActive == _activeFilter;
      return matchesQuery && matchesStatus;
    });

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
                  'Control Active / Inactive Destinations',
                  style: TextStyle(
                    color: _P.deepNavy,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: DashboardStatCard(
                        title: 'Active',
                        value: '$activeCount',
                        icon: Icons.check_circle_rounded,
                        accent: const Color(0xFF43A047),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DashboardStatCard(
                        title: 'Inactive',
                        value: '${_destinations.length - activeCount}',
                        icon: Icons.block_rounded,
                        accent: Colors.redAccent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const DashboardSectionHeader(title: 'All Destinations'),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('administrator_destination_search'),
                        onChanged: (value) => setState(() => _search = value),
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          labelText: 'Search destinations',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    DropdownButton<bool?>(
                      key: const Key('administrator_destination_status_filter'),
                      value: _activeFilter,
                      items: const [
                        DropdownMenuItem<bool?>(
                          value: null,
                          child: Text('All statuses'),
                        ),
                        DropdownMenuItem<bool?>(
                          value: true,
                          child: Text('Active'),
                        ),
                        DropdownMenuItem<bool?>(
                          value: false,
                          child: Text('Inactive'),
                        ),
                      ],
                      onChanged: (value) =>
                          setState(() => _activeFilter = value),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (visibleDestinations.isEmpty)
                  const Card(
                    key: Key('administrator_destinations_empty'),
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('No destinations match these filters.'),
                    ),
                  ),
                ...visibleDestinations.map(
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
  const _VerifyLocationsTab();

  @override
  State<_VerifyLocationsTab> createState() => _VerifyLocationsTabState();
}

class _VerifyLocationsTabState extends State<_VerifyLocationsTab> {
  List<LocationVerification> _pending = [];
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
      final data = await AdministratorService.getPendingVerifications();
      if (mounted) setState(() => _pending = data);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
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
                  'Verify Location Information',
                  style: TextStyle(
                    color: _P.deepNavy,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 20),
                if (_error != null)
                  Card(
                    key: const Key('administrator_location_error'),
                    child: ListTile(
                      title: const Text('Location submissions unavailable'),
                      subtitle: Text(_error!),
                      trailing: IconButton(
                        onPressed: _load,
                        icon: const Icon(Icons.refresh),
                      ),
                    ),
                  )
                else if (_pending.isEmpty)
                  Container(
                    key: const Key('administrator_location_empty'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(40),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Text(
                      'No pending location submissions',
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
                            'Submitted address: ${loc.address} · ${loc.category}',
                            style: const TextStyle(
                              color: _P.inkSoft,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            'Submitted coordinates (unverified): ${loc.lat}, ${loc.lng}',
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
                                    final reason = await _requestSecurityReason(
                                      context,
                                      'Record rejection reason',
                                    );
                                    if (reason == null || reason.isEmpty) {
                                      return;
                                    }
                                    try {
                                      await AdministratorService.rejectVerification(
                                        loc,
                                        reason: reason,
                                      );
                                      await _load();
                                    } catch (error) {
                                      if (mounted) {
                                        setState(
                                          () => _error = error.toString(),
                                        );
                                      }
                                    }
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
                                    final reason = await _requestSecurityReason(
                                      context,
                                      'Record verification reason',
                                    );
                                    if (reason == null || reason.isEmpty) {
                                      return;
                                    }
                                    try {
                                      await AdministratorService.approveVerification(
                                        loc,
                                        reason: reason,
                                      );
                                      await _load();
                                    } catch (error) {
                                      if (mounted) {
                                        setState(
                                          () => _error = error.toString(),
                                        );
                                      }
                                    }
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
  int? _destinationCount;
  int? _pendingLocationCount;
  List<Map<String, dynamic>>? _events;
  String? _error;
  bool _loading = true;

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
    final result = await Future.wait<Object?>([
      _loadCount(AdministratorService.getDestinations()),
      _loadCount(AdministratorService.getPendingVerifications()),
      _loadEvents(),
    ]);
    if (mounted) {
      setState(() {
        _destinationCount = result[0] as int?;
        _pendingLocationCount = result[1] as int?;
        _events = result[2] as List<Map<String, dynamic>>?;
        _loading = false;
      });
    }
  }

  Future<int?> _loadCount(Future<Object?> request) async {
    try {
      final result = await request;
      return result is List ? result.length : null;
    } on Object {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>?> _loadEvents() async {
    try {
      return await AdministratorService.getEvents();
    } on Object catch (error) {
      _error = error.toString();
      return null;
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
                  'Tourism Office Overview and Reports',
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
                      title: 'Destinations',
                      value: _destinationCount?.toString() ?? 'Unavailable',
                      icon: Icons.place_rounded,
                      accent: _P.blue,
                    ),
                    DashboardStatCard(
                      title: 'Pending location submissions',
                      value: _pendingLocationCount?.toString() ?? 'Unavailable',
                      icon: Icons.pending_actions_rounded,
                      accent: const Color(0xFFFFA726),
                    ),
                    DashboardStatCard(
                      title: 'Events and announcements',
                      value: _events?.length.toString() ?? 'Unavailable',
                      icon: Icons.event_available_rounded,
                      accent: const Color(0xFF43A047),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                const DashboardSectionHeader(
                  title: 'Other management capabilities',
                ),
                const SizedBox(height: 12),
                const _UnavailableManagementCard(
                  key: Key('admin_category_activity_unavailable'),
                  title: 'Categories and activities',
                  message:
                      'No verified administrator management contract is available. Category identifiers and activity evidence remain unchanged.',
                ),
                const _UnavailableManagementCard(
                  key: Key('admin_establishment_oversight_unavailable'),
                  title: 'Establishment accreditation and publication',
                  message:
                      'Administrative oversight is unavailable until an authorized service exposes these status dimensions separately.',
                ),
                const _UnavailableManagementCard(
                  key: Key('admin_review_moderation_unavailable'),
                  title: 'Review moderation',
                  message:
                      'Moderation remains unavailable because the application-to-authorized moderation operation is incomplete (SEC-D08).',
                ),
                const SizedBox(height: 28),
                const DashboardSectionHeader(title: 'Events and announcements'),
                const SizedBox(height: 12),
                if (_events == null)
                  Card(
                    key: const Key('administrator_events_unavailable'),
                    child: ListTile(
                      title: const Text('Events are unavailable'),
                      subtitle: Text(_error ?? 'The service returned no data.'),
                      trailing: IconButton(
                        onPressed: _load,
                        icon: const Icon(Icons.refresh),
                      ),
                    ),
                  )
                else if (_events!.isEmpty)
                  const Card(
                    key: Key('administrator_events_empty'),
                    child: ListTile(title: Text('No event records available.')),
                  )
                else
                  for (final event in _events!)
                    Card(
                      key: Key('administrator_event_${event['id']}'),
                      child: ListTile(
                        leading: const Icon(Icons.event_outlined),
                        title: Text(
                          event['title']?.toString() ?? 'Untitled event',
                        ),
                        subtitle: Text(
                          '${event['category'] ?? 'Unclassified'} · ${event['event_date'] ?? 'Date unavailable'}\n'
                          '${event['description'] ?? ''}',
                        ),
                        isThreeLine: true,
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
