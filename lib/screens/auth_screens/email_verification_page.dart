import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/routes.dart';
import '../../services/email_verification_service.dart';
import '../../services/role_service.dart';
import '../../theme/admin_portal_theme.dart';

class EmailVerificationPage extends StatefulWidget {
  final String email;
  final bool resendCooldown;
  final EmailVerificationService? service;

  const EmailVerificationPage({
    super.key,
    required this.email,
    this.resendCooldown = false,
    this.service,
  });

  @override
  State<EmailVerificationPage> createState() => _EmailVerificationPageState();
}

class _EmailVerificationPageState extends State<EmailVerificationPage> {
  final _code = TextEditingController();
  late final EmailVerificationService _service;
  Timer? _timer;
  int _cooldown = 0;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? EmailVerificationService.supabase();
    if (widget.resendCooldown) _startCooldown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) timer.cancel();
    });
  }

  Future<void> _verify() async {
    if (!RegExp(r'^\d{6}$').hasMatch(_code.text.trim())) {
      _message('Enter the six-digit code sent to your email.');
      return;
    }
    setState(() => _working = true);
    try {
      final verified = await _service.verify(widget.email, _code.text);
      if (!verified) {
        _message(
          'Verification could not be completed. Request a new code and try again.',
        );
        return;
      }
      if (!mounted) return;
      final hasUsername = await RoleService.currentUserHasUsername();
      if (!mounted) return;
      if (!hasUsername) {
        Navigator.of(context).pushReplacementNamed(AppRoutes.completeProfile);
        return;
      }
      final role = await RoleService.fetchCurrentUserRole();
      if (!mounted) return;
      await RoleService.routeToRoleHome(context, role);
    } catch (_) {
      _message('Verification failed. Check the code or request another one.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _resend() async {
    if (_cooldown > 0 || _working) return;
    setState(() => _working = true);
    try {
      await _service.resend(widget.email);
      if (mounted) _startCooldown();
      _message('A verification code was requested.');
    } catch (_) {
      _message('A new code could not be requested. Try again later.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(value)));
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: AdminPortalTheme.lightTheme,
    child: Scaffold(
      appBar: AppBar(title: const Text('Verify your email')),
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
                  Text(
                    'Enter the six-digit verification code sent to ${widget.email}.',
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _code,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Six-digit code',
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _working ? null : _verify,
                    child: Text(_working ? 'Verifying…' : 'Verify email'),
                  ),
                  TextButton(
                    onPressed: _working || _cooldown > 0 ? null : _resend,
                    child: Text(
                      _cooldown > 0 ? 'Resend in ${_cooldown}s' : 'Resend code',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
