import 'package:flutter/material.dart';

import '../../models/public_establishment_record.dart';
import '../../services/establishment_directory_repository.dart';
import '../../theme/tourist_planning_theme.dart';

/// Tourist-facing public listing browser. It consumes only records qualified
/// by the injected repository and never uses owner or reservation data.
class EstablishmentDirectoryPage extends StatefulWidget {
  final EstablishmentDirectoryRepository repository;

  const EstablishmentDirectoryPage({
    super.key,
    this.repository = const UnconfiguredEstablishmentDirectoryRepository(),
  });

  @override
  State<EstablishmentDirectoryPage> createState() =>
      _EstablishmentDirectoryPageState();
}

class _EstablishmentDirectoryPageState
    extends State<EstablishmentDirectoryPage> {
  final _search = TextEditingController();
  EstablishmentDirectorySnapshot? _snapshot;
  bool _loading = true;
  String? _error;
  String? _category;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final snapshot = await widget.repository.listEligible(
        search: _search.text,
        category: _category,
      );
      if (!mounted) return;
      setState(() => _snapshot = snapshot);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: TouristPlanningTheme.light,
      child: Builder(builder: _buildPage),
    );
  }

  Widget _buildPage(BuildContext context) {
    final categories =
        (_snapshot?.establishments ?? const <PublicEstablishmentRecord>[])
            .map((item) => item.category)
            .whereType<String>()
            .where((item) => item.trim().isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    return Scaffold(
      appBar: AppBar(title: const Text('Establishment directory')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Browse publicly qualified establishments. Contacting an establishment happens outside SAMAL NAV; this directory does not verify availability or create bookings.',
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('establishment_directory_search'),
                        controller: _search,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _load(),
                        decoration: const InputDecoration(
                          labelText: 'Search establishments',
                          prefixIcon: Icon(Icons.search),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Search',
                      onPressed: _load,
                      icon: const Icon(Icons.arrow_forward),
                    ),
                  ],
                ),
                if (categories.isNotEmpty)
                  DropdownButtonFormField<String?>(
                    key: const Key('establishment_directory_category'),
                    initialValue: _category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('All categories'),
                      ),
                      ...categories.map(
                        (value) => DropdownMenuItem<String?>(
                          value: value,
                          child: Text(value),
                        ),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() => _category = value);
                      _load();
                    },
                  ),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  Card(
                    key: const Key('establishment_directory_unavailable'),
                    child: ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: const Text('Directory unavailable'),
                      subtitle: Text(_error!),
                      trailing: TextButton(
                        onPressed: _load,
                        child: const Text('Retry'),
                      ),
                    ),
                  )
                else if (_snapshot!.establishments.isEmpty)
                  const Card(
                    key: Key('establishment_directory_empty'),
                    child: ListTile(
                      title: Text('No eligible establishments found.'),
                      subtitle: Text(
                        'This does not indicate that no establishments exist; eligible public listings may be unavailable.',
                      ),
                    ),
                  )
                else ...[
                  for (final record in _snapshot!.establishments)
                    Card(
                      key: Key('establishment_${record.id}'),
                      child: ListTile(
                        leading: const Icon(Icons.storefront_outlined),
                        title: Text(record.name),
                        subtitle: Text(
                          [
                            if (record.category != null) record.category!,
                            record.publicLocation,
                          ].join(' · '),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                _EstablishmentDetailPage(record: record),
                          ),
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 12),
                const Text(
                  'Directory information is limited to publicly qualified fields. No booking, payment, or cancellation is available here.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EstablishmentDetailPage extends StatelessWidget {
  final PublicEstablishmentRecord record;

  const _EstablishmentDetailPage({required this.record});

  @override
  Widget build(BuildContext context) => Theme(
    data: TouristPlanningTheme.light,
    child: Scaffold(
      appBar: AppBar(title: Text(record.name)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                record.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              if (record.category != null)
                ListTile(
                  leading: const Icon(Icons.category_outlined),
                  title: const Text('Category'),
                  subtitle: Text(record.category!),
                ),
              ListTile(
                leading: const Icon(Icons.location_on_outlined),
                title: const Text('Public location'),
                subtitle: Text(record.publicLocation),
              ),
              if (record.description != null)
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('About'),
                  subtitle: Text(record.description!),
                ),
              if (record.publicPhone != null)
                ListTile(
                  leading: const Icon(Icons.phone_outlined),
                  title: const Text('Public contact'),
                  subtitle: Text(record.publicPhone!),
                ),
              if (record.latitude != null && record.longitude != null)
                ListTile(
                  leading: const Icon(Icons.map_outlined),
                  title: const Text('Coordinates'),
                  subtitle: Text('${record.latitude}, ${record.longitude}'),
                ),
              const Text(
                'Contact the establishment outside SAMAL NAV to ask about current availability. No external arrangement is confirmed by viewing this page.',
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
