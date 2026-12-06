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
        setState(
          () => _applications = (rows as List).cast<Map<String, dynamic>>(),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Applications could not be loaded.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<String?> _reason(String action) async {
    final controller = TextEditingController();
    final answer = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$action application'),
        content: TextField(
          controller: controller,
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
              final text = controller.text.trim();
              if (text.isNotEmpty) Navigator.pop(context, text);
            },
            child: const Text('Record decision'),
          ),
        ],
      ),
    );
    controller.dispose();
    return answer;
  }

  Future<void> _decide(Map<String, dynamic> application, bool approve) async {
    final reason = await _reason(approve ? 'Approve' : 'Reject');
    if (reason == null || reason.isEmpty) return;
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Decision was not saved. Confirm administrator MFA and retry.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(child: Text(_error!));
    }
    if (_applications.isEmpty) {
      return const Center(child: Text('No pending applications.'));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _applications.length,
        itemBuilder: (context, index) {
          final application = _applications[index];
          final data =
              application['application_data'] as Map<String, dynamic>? ??
              const {};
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
                  Text('Applicant: ${application['applicant_id']}'),
                  Text('Address: ${data['address'] ?? 'Not provided'}'),
                  Text('Category: ${data['category'] ?? 'Not provided'}'),
                  if ((data['description'] as String?)?.isNotEmpty == true)
                    Text('Description: ${data['description']}'),
                  const SizedBox(height: 12),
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
