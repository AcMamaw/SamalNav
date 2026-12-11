import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/role_service.dart';
import '../../theme/admin_portal_theme.dart';

class CompleteSocialProfilePage extends StatefulWidget {
  const CompleteSocialProfilePage({super.key});

  @override
  State<CompleteSocialProfilePage> createState() =>
      _CompleteSocialProfilePageState();
}

class _CompleteSocialProfilePageState extends State<CompleteSocialProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      _message('Please sign in again to finish your profile.');
      return;
    }
    if (user.emailConfirmedAt == null) {
      _message(
        'Verify the email with your identity provider before completing this profile.',
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await Supabase.instance.client
          .from('profiles')
          .update({'username': _usernameController.text.trim()})
          .eq('id', user.id);
      if (!mounted) return;
      final role = await RoleService.fetchCurrentUserRole();
      if (!mounted) return;
      await RoleService.routeToRoleHome(context, role);
    } on PostgrestException {
      _message('That username is unavailable or cannot be saved. Try another.');
    } catch (_) {
      _message('Profile completion failed. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: AdminPortalTheme.lightTheme,
    child: Scaffold(
      appBar: AppBar(title: const Text('Complete your profile')),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Choose a username to finish setting up your tourist account.',
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _usernameController,
                      autocorrect: false,
                      textCapitalization: TextCapitalization.none,
                      decoration: const InputDecoration(labelText: 'Username'),
                      validator: (value) =>
                          RegExp(
                            r'^[A-Za-z0-9_.]{4,30}$',
                          ).hasMatch(value?.trim() ?? '')
                          ? null
                          : 'Use 4–30 letters, numbers, underscores, or periods',
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Saving…' : 'Save username'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
