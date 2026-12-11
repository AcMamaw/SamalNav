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
  const ManagementLoginPage({super.key});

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
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: isError ? Colors.redAccent : Colors.green.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      if (!mounted) return;
      final role = await RoleService.fetchCurrentUserRole();

      // Tourists don't belong on this portal — send them back out.
      if (role == AppRole.tourist) {
        await Supabase.instance.client.auth.signOut();
        if (!mounted) return;
        _showSnack(
          'This portal is for staff accounts only. Please use the regular sign-in.',
          isError: true,
        );
        setState(() => _isLoading = false);
        return;
      }

      await AuditService.log(
        'LOGIN',
        '${role.label} signed in (management portal)',
      );

      if (!mounted) return;
      await RoleService.routeToRoleHome(context, role);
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
    return AdminPortalSignIn(
      form: Form(
        key: _formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              style: const TextStyle(color: AdminPortalTheme.ink),
              decoration: _decoration('Work Email', Icons.email_outlined),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Please enter your email'
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              style: const TextStyle(color: AdminPortalTheme.ink),
              decoration: _decoration('Password', Icons.lock_outline_rounded)
                  .copyWith(
                    suffixIcon: IconButton(
                      tooltip: _obscurePassword
                          ? 'Show password'
                          : 'Hide password',
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: AdminPortalTheme.muted,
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
              child: FilledButton(
                onPressed: _isLoading ? null : _handleLogin,
                style: FilledButton.styleFrom(
                  backgroundColor: AdminPortalTheme.blue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: _isLoading
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Sign In',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () =>
                  Navigator.pushReplacementNamed(context, AppRoutes.login),
              child: const Text('Tourist? Go to Tourist Sign In'),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _decoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: AdminPortalTheme.muted),
      prefixIcon: Icon(icon, color: AdminPortalTheme.muted),
      filled: true,
      fillColor: const Color(0xFFF5F8FD),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AdminPortalTheme.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AdminPortalTheme.blue, width: 1.8),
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
