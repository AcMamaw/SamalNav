import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/password_recovery_service.dart';
import '../../theme/admin_portal_theme.dart';

class PasswordRecoveryPage extends StatefulWidget {
  final String initialEmail;
  final PasswordRecoveryService? service;

  const PasswordRecoveryPage({super.key, this.initialEmail = '', this.service});

  @override
  State<PasswordRecoveryPage> createState() => _PasswordRecoveryPageState();
}

class _PasswordRecoveryPageState extends State<PasswordRecoveryPage> {
  late final PasswordRecoveryService _service;
  late final TextEditingController _email;
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _requested = false;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? PasswordRecoveryService.supabase();
    _email = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _request() async {
    setState(() => _working = true);
    try {
      await _service.request(_email.text);
      if (!mounted) return;
      setState(() => _requested = true);
      _message(
        'If the account can receive recovery email, a code has been sent.',
      );
    } on FormatException catch (error) {
      _message(error.message);
    } catch (_) {
      _message(
        'If the account can receive recovery email, a code has been sent.',
      );
      if (mounted) setState(() => _requested = true);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _complete() async {
    setState(() => _working = true);
    try {
      await _service.complete(
        email: _email.text,
        code: _code.text,
        newPassword: _password.text,
      );
      if (!mounted) return;
      _message('Password updated. Sign in with your new password.');
      Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
    } on FormatException catch (error) {
      _message(error.message);
    } catch (_) {
      _message(
        'Recovery could not be completed. Check the code and try again.',
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: AdminPortalTheme.lightTheme,
    child: Scaffold(
      appBar: AppBar(title: const Text('Password recovery')),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Request a recovery code, then enter it with your new password.',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email address',
                    ),
                  ),
                  if (!_requested) ...[
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _working ? null : _request,
                      child: Text(
                        _working ? 'Requesting…' : 'Send recovery code',
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 16),
                    TextField(
                      controller: _code,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Six-digit recovery code',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _password,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'New password',
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _working ? null : _complete,
                      child: Text(_working ? 'Updating…' : 'Update password'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
