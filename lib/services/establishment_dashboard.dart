import 'package:flutter/material.dart';

import '../models/app_role.dart';
import '../models/establishment.dart';
import '../services/establishment_service.dart';
import '../services/role_service.dart';
import '../theme/palette.dart';

typedef OwnerEstablishmentsLoader = Future<List<Establishment>> Function();
typedef OwnerDashboardAuthorizer = Future<bool> Function(BuildContext context);
typedef OwnerAccountIdReader = String? Function();

/// The routed Private Establishment Owner dashboard.
///
/// It intentionally renders only the fields in [Establishment]. Management
/// actions that lack an owner-scoped service contract are shown as unavailable.
class EstablishmentDashboard extends StatefulWidget {
  const EstablishmentDashboard({
    super.key,
    this.loadEstablishments,
    this.authorizeOwner,
    this.currentOwnerId,
    this.signOut,
  });

  final OwnerEstablishmentsLoader? loadEstablishments;
  final OwnerDashboardAuthorizer? authorizeOwner;
  final OwnerAccountIdReader? currentOwnerId;
  final Future<void> Function(BuildContext context)? signOut;

  @override
  State<EstablishmentDashboard> createState() => _EstablishmentDashboardState();
}

class _EstablishmentDashboardState extends State<EstablishmentDashboard> {
  List<Establishment> _establishments = const [];
  String? _selectedId;
  bool _loading = true;
  bool _authorized = false;
  String? _error;
  int _loadGeneration = 0;

  OwnerEstablishmentsLoader get _loader =>
      widget.loadEstablishments ?? EstablishmentService.getMyEstablishments;
  String? get _ownerId =>
      widget.currentOwnerId?.call() ?? EstablishmentService.currentOwnerId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    bool authorized;
    try {
      final authorize = widget.authorizeOwner ?? _authorizeOwner;
      authorized = await authorize(context);
    } catch (_) {
      authorized = false;
    }
    if (!mounted || generation != _loadGeneration) return;
    if (!authorized) {
      setState(() {
        _authorized = false;
        _establishments = const [];
        _selectedId = null;
      });
      setState(() => _loading = false);
      return;
    }

    String? ownerIdBeforeLoad;
    try {
      ownerIdBeforeLoad = _ownerId;
    } catch (_) {
      ownerIdBeforeLoad = null;
    }
    if (ownerIdBeforeLoad == null || ownerIdBeforeLoad.trim().isEmpty) {
      setState(() {
        _authorized = false;
        _establishments = const [];
        _selectedId = null;
        _loading = false;
      });
      return;
    }
    try {
      final records = await _loader();
      if (!mounted || generation != _loadGeneration) return;
      if (ownerIdBeforeLoad != _ownerId) {
        setState(() {
          _authorized = false;
          _establishments = const [];
          _selectedId = null;
        });
        return;
      }
      final unique = <String, Establishment>{};
      for (final record in records) {
        final id = record.id.trim();
        final belongsToOwner = record.ownerId == ownerIdBeforeLoad;
        if (id.isNotEmpty && belongsToOwner) {
          unique.putIfAbsent(id, () => record);
        }
      }
      final available = unique.values.toList(growable: false);
      final previousId = _selectedId;
      final retained = available.any((record) => record.id == previousId);
      setState(() {
        _authorized = true;
        _establishments = available;
        _selectedId = retained
            ? previousId
            : (available.isEmpty ? null : available.first.id);
      });
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _authorized = true;
        _establishments = const [];
        _selectedId = null;
        _error = 'Establishments could not be loaded. Try again.';
      });
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  Future<bool> _authorizeOwner(BuildContext context) async {
    final role = await RoleService.fetchCurrentUserRole();
    if (role == AppRole.establishmentOwner) return true;
    if (!context.mounted) return false;
    await RoleService.guardRoute(
      context,
      allowedRoles: const [AppRole.establishmentOwner],
    );
    return false;
  }

  Future<void> _signOut() async {
    final signOut = widget.signOut ?? RoleService.signOutAndGoLanding;
    await signOut(context);
  }

  void _selectEstablishment(String? id) {
    if (id == null || !_establishments.any((item) => item.id == id)) return;
    setState(() => _selectedId = id);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_authorized) return const Scaffold(body: SizedBox.shrink());
    if (_error != null || _establishments.isEmpty) {
      return _OwnerEmptyState(
        error: _error,
        onRetry: _load,
        onSignOut: _signOut,
      );
    }

    final selected = _establishments.where((e) => e.id == _selectedId);
    if (selected.isEmpty) {
      // A stale selection is cleared before any establishment-scoped content
      // is built. A retry reloads the server-authorized set.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _selectedId = _establishments.first.id);
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final establishment = selected.first;

    return _OwnerDashboardShell(
      onSignOut: _signOut,
      navItems: const [
        _OwnerNavItem(icon: Icons.dashboard_outlined, label: 'Overview'),
        _OwnerNavItem(icon: Icons.store_outlined, label: 'Details'),
        _OwnerNavItem(icon: Icons.local_activity_outlined, label: 'Activities'),
        _OwnerNavItem(icon: Icons.rate_review_outlined, label: 'Reviews'),
      ],
      pages: [
        _OwnerOverview(
          establishments: _establishments,
          selected: establishment,
          onSelect: _selectEstablishment,
          onRetry: _load,
        ),
        _EstablishmentDetails(establishment: establishment),
        const _UnavailableOwnerModule(
          title: 'Activity management',
          message:
              'Activity records can’t be managed here because an authorized owner-scoped activity service is not available.',
          icon: Icons.local_activity_outlined,
        ),
        const _UnavailableOwnerModule(
          title: 'Reviews',
          message:
              'Owner-scoped review access is not available in the current verified application contract.',
          icon: Icons.rate_review_outlined,
        ),
      ],
    );
  }
}

class _OwnerNavItem {
  const _OwnerNavItem({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

class _OwnerDashboardShell extends StatefulWidget {
  const _OwnerDashboardShell({
    required this.navItems,
    required this.pages,
    required this.onSignOut,
  });
  final List<_OwnerNavItem> navItems;
  final List<Widget> pages;
  final VoidCallback onSignOut;

  @override
  State<_OwnerDashboardShell> createState() => _OwnerDashboardShellState();
}

class _OwnerDashboardShellState extends State<_OwnerDashboardShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FC),
      appBar: AppBar(
        backgroundColor: AppPalette.deepNavy,
        foregroundColor: Colors.white,
        title: const Text('Owner workspace'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: widget.onSignOut,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: Row(
        children: [
          if (wide)
            NavigationRail(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) =>
                  setState(() => _selectedIndex = index),
              labelType: NavigationRailLabelType.all,
              destinations: widget.navItems
                  .map(
                    (item) => NavigationRailDestination(
                      icon: Icon(item.icon),
                      label: Text(item.label),
                    ),
                  )
                  .toList(growable: false),
            ),
          Expanded(
            child: IndexedStack(index: _selectedIndex, children: widget.pages),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) =>
                  setState(() => _selectedIndex = index),
              destinations: widget.navItems
                  .map(
                    (item) => NavigationDestination(
                      icon: Icon(item.icon),
                      label: item.label,
                    ),
                  )
                  .toList(growable: false),
            ),
    );
  }
}

class _OwnerEmptyState extends StatelessWidget {
  const _OwnerEmptyState({
    required this.error,
    required this.onRetry,
    required this.onSignOut,
  });

  final String? error;
  final VoidCallback onRetry;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF4F7FC),
    appBar: AppBar(
      title: const Text('Owner workspace'),
      actions: [
        IconButton(
          tooltip: 'Sign out',
          onPressed: onSignOut,
          icon: const Icon(Icons.logout),
        ),
      ],
    ),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                error == null ? Icons.store_outlined : Icons.cloud_off_outlined,
                size: 56,
                color: AppPalette.blue,
              ),
              const SizedBox(height: 16),
              Text(
                error == null
                    ? 'No establishment linked'
                    : 'Establishments unavailable',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                error ??
                    'No establishment is currently linked to this owner account. Contact an authorized administrator for help.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              if (error != null)
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _OwnerOverview extends StatelessWidget {
  const _OwnerOverview({
    required this.establishments,
    required this.selected,
    required this.onSelect,
    required this.onRetry,
  });

  final List<Establishment> establishments;
  final Establishment selected;
  final ValueChanged<String?> onSelect;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _OwnerPageFrame(
    children: [
      Text(
        'Your workspace',
        style: Theme.of(
          context,
        ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 6),
      const Text(
        'Manage information for establishments authorized to this account.',
      ),
      const SizedBox(height: 22),
      _EstablishmentPicker(
        establishments: establishments,
        selected: selected,
        onSelect: onSelect,
      ),
      const SizedBox(height: 18),
      _SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Eyebrow('SELECTED ESTABLISHMENT'),
            const SizedBox(height: 8),
            Text(
              selected.name,
              key: const Key('owner-selected-name'),
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              overflow: TextOverflow.ellipsis,
              maxLines: 3,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _StatusChip(
                  label: switch (selected.isVerified) {
                    true => 'Verified',
                    false => 'Not verified',
                    null => 'Verification status unavailable',
                  },
                  good: selected.isVerified == true,
                ),
                _StatusChip(label: 'Accreditation unavailable', good: false),
                _StatusChip(label: 'Active status unavailable', good: false),
                _StatusChip(
                  label: 'Public listing status unavailable',
                  good: false,
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 760 ? 3 : 1;
          final cards = <Widget>[
            _SummaryCard(
              icon: Icons.store_mall_directory_outlined,
              label: 'Authorized establishments',
              value: '${establishments.length}',
              detail: 'Loaded for this signed-in owner',
            ),
            _SummaryCard(
              icon: Icons.category_outlined,
              label: 'Category',
              value: selected.category,
              detail: 'Current establishment record',
            ),
            _SummaryCard(
              icon: Icons.place_outlined,
              label: 'Address',
              value: selected.address?.trim().isNotEmpty == true
                  ? selected.address!.trim()
                  : 'Not provided',
              detail: 'Current establishment record',
            ),
          ];
          if (columns == 1) return Column(children: cards);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                Expanded(child: cards[i]),
                if (i != cards.length - 1) const SizedBox(width: 12),
              ],
            ],
          );
        },
      ),
      const SizedBox(height: 18),
      _SurfaceCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline, color: AppPalette.blue),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Information shown here comes from the owner-scoped establishment record. Editing, activity, pricing, operating-hours, accreditation and publication actions are unavailable until their authorized service contracts are established.',
              ),
            ),
            IconButton(
              tooltip: 'Refresh establishments',
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
      ),
    ],
  );
}

class _EstablishmentPicker extends StatelessWidget {
  const _EstablishmentPicker({
    required this.establishments,
    required this.selected,
    required this.onSelect,
  });

  final List<Establishment> establishments;
  final Establishment selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    if (establishments.length == 1) {
      return _SurfaceCard(
        child: Row(
          children: [
            const Icon(Icons.verified_user_outlined, color: AppPalette.blue),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                selected.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }
    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Eyebrow('SELECT AN ESTABLISHMENT'),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            key: const Key('owner-establishment-selector'),
            initialValue: selected.id,
            isExpanded: true,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            items: establishments
                .map(
                  (item) => DropdownMenuItem<String>(
                    value: item.id,
                    child: Text(item.name, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(growable: false),
            onChanged: onSelect,
          ),
        ],
      ),
    );
  }
}

class _EstablishmentDetails extends StatelessWidget {
  const _EstablishmentDetails({required this.establishment});
  final Establishment establishment;

  @override
  Widget build(BuildContext context) => _OwnerPageFrame(
    children: [
      Text(
        'Establishment information',
        style: Theme.of(
          context,
        ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 6),
      const Text(
        'Read-only details returned by the current owner-scoped service.',
      ),
      const SizedBox(height: 18),
      _SurfaceCard(
        child: Column(
          children: [
            _DetailRow(label: 'Establishment', value: establishment.name),
            _DetailRow(label: 'Category', value: establishment.category),
            _DetailRow(
              label: 'Address',
              value: establishment.address?.trim().isNotEmpty == true
                  ? establishment.address!.trim()
                  : 'Not provided',
            ),
            _DetailRow(
              label: 'Verification',
              value: switch (establishment.isVerified) {
                true => 'Verified',
                false => 'Not verified',
                null => 'Unavailable',
              },
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      const _UnavailableNotice(
        message:
            'This application does not currently provide an authorized owner edit operation for these fields.',
      ),
    ],
  );
}

class _UnavailableOwnerModule extends StatelessWidget {
  const _UnavailableOwnerModule({
    required this.title,
    required this.message,
    required this.icon,
  });
  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => _OwnerPageFrame(
    children: [
      Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 14),
      _SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppPalette.blue, size: 30),
            const SizedBox(height: 12),
            const _StatusChip(label: 'Unavailable', good: false),
            const SizedBox(height: 12),
            Text(message),
          ],
        ),
      ),
    ],
  );
}

class _OwnerPageFrame extends StatelessWidget {
  const _OwnerPageFrame({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFF4F7FC),
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ),
      ),
    ),
  );
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppPalette.iceBlue),
    ),
    child: child,
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.detail,
  });
  final IconData icon;
  final String label;
  final String value;
  final String detail;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppPalette.blue),
          const SizedBox(height: 12),
          Text(label, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 5),
          Text(
            value,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(detail, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    ),
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 125,
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(value, softWrap: true)),
      ],
    ),
  );
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: Theme.of(context).textTheme.labelSmall?.copyWith(
      color: AppPalette.inkSoft,
      letterSpacing: 1.1,
      fontWeight: FontWeight.w800,
    ),
  );
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.good});
  final String label;
  final bool good;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: good ? const Color(0xFFE4F4EC) : const Color(0xFFF0F2F5),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: good ? const Color(0xFF176B45) : AppPalette.inkSoft,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
    ),
  );
}

class _UnavailableNotice extends StatelessWidget {
  const _UnavailableNotice({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => _SurfaceCard(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline, color: AppPalette.blue),
        const SizedBox(width: 12),
        Expanded(child: Text(message)),
      ],
    ),
  );
}
