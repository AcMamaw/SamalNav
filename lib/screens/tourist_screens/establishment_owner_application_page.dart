import 'package:flutter/material.dart';

import '../../services/establishment_owner_application_service.dart';

class EstablishmentOwnerApplicationPage extends StatefulWidget {
  const EstablishmentOwnerApplicationPage({super.key});

  @override
  State<EstablishmentOwnerApplicationPage> createState() =>
      _EstablishmentOwnerApplicationPageState();
}

class _EstablishmentOwnerApplicationPageState
    extends State<EstablishmentOwnerApplicationPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _category = TextEditingController();
  final _description = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _category.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      await EstablishmentOwnerApplicationService.submit(
        establishmentName: _name.text,
        address: _address.text,
        category: _category.text,
        description: _description.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Application submitted for administrator review.'),
        ),
      );
      Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Application could not be submitted. Check pending requests and try again.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Apply as an establishment owner')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Text(
                  'An administrator must review and approve this application. Submission does not verify, activate, or publish an establishment.',
                ),
                const SizedBox(height: 20),
                _field(_name, 'Establishment name'),
                _field(_address, 'Address'),
                _field(_category, 'Category'),
                _field(
                  _description,
                  'Description',
                  required: false,
                  maxLines: 3,
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _submitting ? null : _submit,
                  child: Text(
                    _submitting ? 'Submitting…' : 'Submit for review',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = true,
    int maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: controller,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      validator: (value) => required && (value == null || value.trim().isEmpty)
          ? '$label is required'
          : null,
    ),
  );
}
