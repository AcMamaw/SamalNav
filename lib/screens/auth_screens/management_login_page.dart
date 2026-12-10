import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/routes.dart';
import '../../models/app_role.dart';
import '../../services/audit_service.dart';
import '../../services/role_service.dart';
import '../../theme/admin_portal_theme.dart';
import '../../widgets/admin_portal_sign_in.dart';

/// Separate sign-in screen for Establishment Owner, Administrator, and
/// Super Admin accounts. Tourists cannot use this to reach their
/// dashboard — they're redirected to the regular /login page instead.
class ManagementLoginPage extends StatefulWidget {
  const ManagementLoginPage({super.key, this.administratorPortal = false});

  final bool administratorPortal;

  @override
  State<ManagementLoginPage> createState() => _ManagementLoginPageState();
}

class _ManagementLoginPageState extends State<ManagementLoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        backgroundColor: isError ? Colors.redAccent : Colors.green.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _handleLogin() async {
    if (_isLoading || !_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _emailController.text.trim(),
        password: widget.administratorPortal
            ? _passwordController.text
            : _passwordController.text.trim(),
      );

      if (!mounted) return;
      final role = widget.administratorPortal
          ? await RoleService.fetchAdministratorPortalRole()
          : await RoleService.fetchCurrentUserRole();

      // Tourists don't belong on this portal — send them back out.
      if (role == null || role == AppRole.tourist) {
        await Supabase.instance.client.auth.signOut();
        if (!mounted) return;
        _showSnack(
          widget.administratorPortal
              ? 'Your account does not have administrator portal access.'
              : 'This portal is for staff accounts only. Please use the regular sign-in.',
          isError: true,
        );
        setState(() => _isLoading = false);
        return;
      }

      await AuditService.log('LOGIN', '${role.label} signed in (management portal)');

      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed(
        widget.administratorPortal
            ? AppRoutes.administrator
            : RoleService.homeRouteFor(role),
      );
    } on AuthException catch (error) {
      _showSnack(error.message, isError: true);
    } catch (error) {
      _showSnack('An error occurred: $error', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.administratorPortal) {
      return AdminPortalSignIn(form: _buildForm());
    }
    return Scaffold(
      backgroundColor: const Color(0xFF0D1B2A),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(height: 40),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withValues(alpha: 0.2), width: 1.5),
                    ),
                    child: const Icon(Icons.admin_panel_settings_rounded, color: Colors.white, size: 44),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Management Portal',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'For Establishment Owner, Administrator & Super Admin accounts',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white60, fontSize: 13),
                  ),
                  const SizedBox(height: 32),

                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                    ),
                    child: _buildForm(),
                  ),

                  const SizedBox(height: 28),
                  TextButton(
                    onPressed: () => Navigator.pushReplacementNamed(context, AppRoutes.login),
                    child: const Text(
                      'Not staff? Go to Tourist Sign In',
                      style: TextStyle(color: Colors.white60),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm() {
    final portal = widget.administratorPortal;
    final foreground = portal ? AdminPortalTheme.ink : Colors.white;
    final buttonBackground = portal ? AdminPortalTheme.blue : Colors.white;
    final buttonForeground = portal ? Colors.white : const Color(0xFF0D1B2A);
    return Form(
      key: _formKey,
      child: Column(
        children: [
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            style: TextStyle(color: foreground),
            decoration: _decoration('Work Email', Icons.email_outlined),
            validator: (v) => (v == null || v.trim().isEmpty)
                ? 'Please enter your email'
                : null,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            onFieldSubmitted: (_) => _handleLogin(),
            style: TextStyle(color: foreground),
            decoration: _decoration('Password', Icons.lock_outline_rounded).copyWith(
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: foreground.withValues(alpha: 0.7),
                ),
              ),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Please enter your password';
              if (v.length < 6) return 'Minimum 6 characters';
              return null;
            },
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _handleLogin,
              style: ElevatedButton.styleFrom(
                backgroundColor: buttonBackground,
                foregroundColor: buttonForeground,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
              ),
              child: _isLoading
                  ? SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: buttonForeground),
                    )
                  : const Text('Sign In', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _decoration(String label, IconData icon) {
    if (widget.administratorPortal) {
      return InputDecoration(labelText: label, prefixIcon: Icon(icon));
    }
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white60),
      prefixIcon: Icon(icon, color: Colors.white54),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.06),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2), width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.white, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.8),
      ),
      errorStyle: const TextStyle(color: Colors.redAccent),
    );
  }
}
