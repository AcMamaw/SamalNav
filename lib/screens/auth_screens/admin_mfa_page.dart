import 'package:flutter/material.dart';
import '../../models/app_role.dart';
import '../../services/admin_mfa_service.dart';
import '../../services/role_service.dart';
import '../../theme/admin_portal_theme.dart';

class AdminMfaPage extends StatefulWidget {
  final AdminMfaService? service;

  const AdminMfaPage({super.key, this.service});

  @override
  State<AdminMfaPage> createState() => _AdminMfaPageState();
}

class _AdminMfaPageState extends State<AdminMfaPage> {
  late final AdminMfaService _service;
  final _codeController = TextEditingController();
  AdminMfaGate? _gate;
  TotpEnrollmentData? _enrollment;
  bool _working = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? AdminMfaService.supabase();
    _load();
  }

  @override
  void dispose() {
    _codeController.dispose();
    _enrollment = null;
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final role = await RoleService.fetchCurrentUserRole();
      if (!mounted) return;
      if (role != AppRole.administrator && role != AppRole.superAdmin) {
        Navigator.of(
          context,
        ).pushNamedAndRemoveUntil(RoleService.homeRouteFor(role), (_) => false);
        return;
      }
      final gate = await _service.inspect();
      if (!mounted) return;
      setState(() => _gate = gate);
      if (gate.disposition == AdminMfaDisposition.enrollmentRequired) {
        final enrollment = await _service.beginEnrollment();
        if (mounted) setState(() => _enrollment = enrollment);
      } else if (gate.disposition == AdminMfaDisposition.permitted) {
        _continueToAdmin(role);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _loadError = 'MFA could not be initialized. Try again later.',
        );
      }
    }
  }

  Future<void> _submit() async {
    final gate = _gate;
    if (gate == null) return;
    setState(() => _working = true);
    try {
      final ok = switch (gate.disposition) {
        AdminMfaDisposition.enrollmentRequired when _enrollment != null =>
          await _service.verifyEnrollment(
            _enrollment!.factorId,
            _codeController.text.trim(),
          ),
        AdminMfaDisposition.challengeRequired when gate.factorId != null =>
          await _service.challenge(gate.factorId!, _codeController.text.trim()),
        _ => false,
      };
      if (!ok) {
        _message(
          'The authenticator code was not accepted. Check it and retry.',
        );
        return;
      }
      final role = await RoleService.fetchCurrentUserRole();
      final verifiedGate = await _service.inspect();
      if (verifiedGate.disposition != AdminMfaDisposition.permitted) {
        _message('The required assurance level could not be confirmed.');
        return;
      }
      _enrollment = null;
      if (mounted) _continueToAdmin(role);
    } catch (_) {
      _message('MFA verification failed. Check the code or try again.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  void _continueToAdmin(AppRole role) {
    if (!mounted) return;
    Navigator.of(
      context,
    ).pushNamedAndRemoveUntil(RoleService.homeRouteFor(role), (_) => false);
  }

  void _message(String value) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(value)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final gate = _gate;
    final enrolling =
        gate?.disposition == AdminMfaDisposition.enrollmentRequired;
    return Theme(
      data: AdminPortalTheme.lightTheme,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Administrator security verification'),
        ),
        body: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: _loadError != null
                    ? Text(_loadError!)
                    : gate == null || (enrolling && _enrollment == null)
                    ? const CircularProgressIndicator()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            enrolling
                                ? 'Add this TOTP key to an authenticator app, then enter its six-digit code.'
                                : 'Enter the current six-digit code from your authenticator app.',
                          ),
                          if (enrolling) ...[
                            const SizedBox(height: 16),
                            const Text('Authenticator setup URI'),
                            SelectableText(_enrollment!.uri),
                            const SizedBox(height: 12),
                            const Text('Manual setup key'),
                            SelectableText(_enrollment!.secret),
                            const SizedBox(height: 12),
                            const Text(
                              'Keep this key private. It is shown only during enrollment.',
                            ),
                          ],
                          const SizedBox(height: 20),
                          TextField(
                            controller: _codeController,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            decoration: const InputDecoration(
                              labelText: 'Authenticator code',
                            ),
                          ),
                          FilledButton(
                            onPressed: _working ? null : _submit,
                            child: Text(
                              _working
                                  ? 'Verifying…'
                                  : enrolling
                                  ? 'Verify and enable MFA'
                                  : 'Verify and continue',
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Factor removal and account recovery are disabled here. Contact the authorized account administrator; no email or role-based bypass is available.',
                          ),
                          TextButton(
                            onPressed: _working
                                ? null
                                : () async {
                                    await RoleService.signOutAndGoLanding(
                                      context,
                                    );
                                  },
                            child: const Text('Sign out'),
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
}
