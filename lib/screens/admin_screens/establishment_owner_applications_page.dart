import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class EstablishmentOwnerApplicationsPage extends StatefulWidget {
  const EstablishmentOwnerApplicationsPage({super.key});

  @override
  State<EstablishmentOwnerApplicationsPage> createState() =>
      _EstablishmentOwnerApplicationsPageState();
}

class _EstablishmentOwnerApplicationsPageState
    extends State<EstablishmentOwnerApplicationsPage> {
  List<Map<String, dynamic>> _applications = const [];
  bool _loading = true;
  String? _error;
  String? _actionError;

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
      final rows = await Supabase.instance.client
          .from('establishment_owner_applications')
          .select(
            'id,applicant_id,establishment_name,application_data,created_at',
          )
          .eq('status', 'pending')
          .order('created_at');
      if (mounted) {
        setState(() {
          _applications = (rows as List)
              .whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList(growable: false);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Applications could not be loaded.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<String?> _reason(String action) async {
    return showDialog<String>(
      context: context,
      builder: (_) => _ApplicationDecisionReasonDialog(action: action),
    );
  }

  Future<void> _decide(Map<String, dynamic> application, bool approve) async {
    final reason = await _reason(approve ? 'Approve' : 'Reject');
    if (reason == null || reason.isEmpty) return;
    setState(() => _actionError = null);
    try {
      await Supabase.instance.client.rpc(
        'decide_establishment_owner_application',
        params: {
          'p_application_id': application['id'],
          'p_approve': approve,
          'p_reason': reason,
        },
      );
      await _load();
    } catch (_) {
      if (mounted) {
        setState(
          () => _actionError =
              'Decision was not saved. Confirm administrator MFA and retry.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Card(
                  key: const Key('owner_applications_error'),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_outlined, size: 32),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : _applications.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              children: const [
                Card(
                  key: Key('owner_applications_empty'),
                  child: ListTile(
                    leading: Icon(Icons.inbox_outlined),
                    title: Text('No pending applications.'),
                  ),
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              itemCount: _applications.length,
              itemBuilder: (context, index) {
                final application = _applications[index];
                final rawData = application['application_data'];
                final data = rawData is Map
                    ? Map<String, dynamic>.from(rawData)
                    : const <String, dynamic>{};
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          application['establishment_name'] as String? ??
                              'Establishment',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text('Address: ${data['address'] ?? 'Not provided'}'),
                        Text('Category: ${data['category'] ?? 'Not provided'}'),
                        if ((data['description'] as String?)?.isNotEmpty ==
                            true)
                          Text('Description: ${data['description']}'),
                        const SizedBox(height: 12),
                        if (_actionError != null) ...[
                          Text(
                            _actionError!,
                            key: const Key('owner_application_action_error'),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton(
                              onPressed: () => _decide(application, false),
                              child: const Text('Reject'),
                            ),
                            FilledButton(
                              onPressed: () => _decide(application, true),
                              child: const Text('Approve owner'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _ApplicationDecisionReasonDialog extends StatefulWidget {
  const _ApplicationDecisionReasonDialog({required this.action});

  final String action;

  @override
  State<_ApplicationDecisionReasonDialog> createState() =>
      _ApplicationDecisionReasonDialogState();
}

class _ApplicationDecisionReasonDialogState
    extends State<_ApplicationDecisionReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('${widget.action} application'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      maxLines: 3,
      decoration: const InputDecoration(
        labelText: 'Decision reason (required)',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          final text = _controller.text.trim();
          if (text.isNotEmpty) Navigator.pop(context, text);
        },
        child: const Text('Record decision'),
      ),
    ],
  );
}
