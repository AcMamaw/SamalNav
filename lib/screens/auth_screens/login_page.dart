import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/routes.dart';
import '../../services/audit_service.dart';
import '../../services/role_service.dart';
import '../../services/username_signin_service.dart';
import '../../services/oauth_signin_service.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _isSocialLoading = false;
  bool _routingAfterAuthentication = false;
  StreamSubscription<AuthState>? _authSubscription;

  late AnimationController _animController;
  late Animation<double> _fadeIn;
  late Animation<Offset> _slideUp;

  @override
  void initState() {
    super.initState();
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((
      state,
    ) {
      if (state.event == AuthChangeEvent.signedIn ||
          (state.event == AuthChangeEvent.initialSession &&
              state.session != null)) {
        _routeAfterAuthentication();
      }
    });
    _animController = AnimationController(
      duration: const Duration(milliseconds: 900),
      vsync: this,
    );
    _fadeIn = CurvedAnimation(parent: _animController, curve: Curves.easeIn);
    _slideUp = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _animController, curve: Curves.easeOut));
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    _authSubscription?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // ── Shared snackbar helper (matches Register page styling) ──────────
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

  // ── Email OR Username + Password login ───────────────────────────────
  void _handleLogin() async {
    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);
      try {
        String loginInput = _emailController.text.trim();
        final password = _passwordController.text;
        if (loginInput.contains('@')) {
          await Supabase.instance.client.auth.signInWithPassword(
            email: loginInput,
            password: password,
          );
        } else {
          await UsernameSignInService.supabase().signIn(loginInput, password);
        }
        await _routeAfterAuthentication();
      } on AuthException {
        _showSnack(
          'Sign-in failed. Check your credentials or verify your email.',
          isError: true,
        );
      } catch (_) {
        _showSnack(
          'Sign-in failed. Check your credentials or verify your email.',
          isError: true,
        );
      } finally {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    }
  }

  Future<void> _routeAfterAuthentication() async {
    if (_routingAfterAuthentication || !mounted) return;
    _routingAfterAuthentication = true;
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null || user.emailConfirmedAt == null) {
        final email = user?.email;
        await Supabase.instance.client.auth.signOut();
        if (mounted && email != null && email.isNotEmpty) {
          Navigator.of(context).pushReplacementNamed(
            AppRoutes.verifyEmail,
            arguments: {'email': email, 'resendCooldown': false},
          );
          return;
        }
        _routingAfterAuthentication = false;
        _showSnack('Verify your email before signing in.', isError: true);
        return;
      }
      if (!await RoleService.currentUserHasUsername()) {
        if (mounted) {
          Navigator.of(context).pushReplacementNamed('/complete-profile');
        }
        return;
      }
      final role = await RoleService.fetchCurrentUserRole();
      await AuditService.log('LOGIN', '${role.label} signed in');
      if (mounted) {
        await RoleService.routeToRoleHome(context, role);
      }
    } catch (_) {
      _routingAfterAuthentication = false;
      _showSnack(
        'Sign-in could not be completed. Please try again.',
        isError: true,
      );
    }
  }

  // ── Google OAuth ──────────────────────────────────────────────────────
  Future<void> _signInWithGoogle() async {
    setState(() => _isSocialLoading = true);
    try {
      await OAuthSignInService.supabase().google(
        isWeb: kIsWeb,
        webOrigin: Uri.base.origin,
        webBasePath: Uri.base.path,
      );
      // Navigation to /home happens automatically via your auth state
      // listener (e.g. in main.dart) once the OAuth redirect completes.
    } catch (_) {
      _showSnack(
        'Google sign-in could not be completed. Try again.',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isSocialLoading = false);
    }
  }

  // ── Facebook OAuth ────────────────────────────────────────────────────
  Future<void> _signInWithFacebook() async {
    setState(() => _isSocialLoading = true);
    try {
      await OAuthSignInService.supabase().facebook(
        isWeb: kIsWeb,
        webOrigin: Uri.base.origin,
        webBasePath: Uri.base.path,
      );
    } catch (_) {
      _showSnack(
        'Facebook sign-in could not be completed. Try again.',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isSocialLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: const Key('login_page_dismiss'),
      direction: DismissDirection.down,
      onDismissed: (_) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // ── Background image ────────────────────────────────────────
            Image.asset(
              'assets/images/landing_samal_golden_hour.png',
              fit: BoxFit.cover,
              alignment: const Alignment(-0.22, 0),
              excludeFromSemantics: true,
              errorBuilder: (context, error, stackTrace) => Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xFF0D3B6E),
                      Color(0xFF1B6CA8),
                      Color(0xFF1A7C6E),
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),

            // ── Heavy dark overlay so the form is readable ──────────────
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF061020).withValues(alpha: 0.52),
                    const Color(0xFF061020).withValues(alpha: 0.72),
                    const Color(0xFF061020).withValues(alpha: 0.92),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
            // ── Visual Drag Handle ──────────────────────────────────────
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Container(
                  height: 40,
                  alignment: Alignment.topCenter,
                  padding: const EdgeInsets.only(top: 12),
                  child: Container(
                    width: 50,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ),

            // ── Main scrollable content ─────────────────────────────────
            SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 20,
                ),
                child: Center(
                  child: FadeTransition(
                    opacity: _fadeIn,
                    child: SlideTransition(
                      position: _slideUp,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 500),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(height: 50),

                            // Avatar icon
                            Container(
                              padding: const EdgeInsets.all(22),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.3),
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.person_rounded,
                                color: Colors.white,
                                size: 52,
                              ),
                            ),
                            const SizedBox(height: 24),

                            const Text(
                              'Welcome Back!',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Sign in to continue to SamalNav',
                              style: TextStyle(
                                color: Colors.white60,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 36),

                            // ── Glass form card ───────────────────────────
                            Container(
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  width: 1.5,
                                ),
                              ),
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  children: [
                                    // Email or Username
                                    TextFormField(
                                      controller: _emailController,
                                      keyboardType: TextInputType.emailAddress,
                                      style: const TextStyle(
                                        color: Colors.white,
                                      ),
                                      decoration: _inputDecoration(
                                        label: 'Email or Username',
                                        icon: Icons.person_outline_rounded,
                                      ),
                                      validator: (val) {
                                        if (val == null || val.trim().isEmpty) {
                                          return 'Please enter your email or username';
                                        }
                                        return null;
                                      },
                                    ),
                                    const SizedBox(height: 16),

                                    // Password
                                    TextFormField(
                                      controller: _passwordController,
                                      obscureText: _obscurePassword,
                                      style: const TextStyle(
                                        color: Colors.white,
                                      ),
                                      decoration:
                                          _inputDecoration(
                                            label: 'Password',
                                            icon: Icons.lock_outline_rounded,
                                          ).copyWith(
                                            suffixIcon: IconButton(
                                              onPressed: () => setState(() {
                                                _obscurePassword =
                                                    !_obscurePassword;
                                              }),
                                              icon: Icon(
                                                _obscurePassword
                                                    ? Icons
                                                          .visibility_off_outlined
                                                    : Icons.visibility_outlined,
                                                color: Colors.white54,
                                              ),
                                            ),
                                          ),
                                      validator: (val) {
                                        if (val == null || val.isEmpty) {
                                          return 'Please enter your password';
                                        }
                                        if (val.length < 6) {
                                          return 'Minimum 6 characters';
                                        }
                                        return null;
                                      },
                                    ),

                                    // Forgot password
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton(
                                        onPressed: () =>
                                            Navigator.of(context).pushNamed(
                                              AppRoutes.passwordRecovery,
                                              arguments: {
                                                'email': _emailController.text
                                                    .trim(),
                                              },
                                            ),
                                        child: const Text(
                                          'Forgot Password?',
                                          style: TextStyle(
                                            color: Colors.white60,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),

                                    // Sign In button
                                    SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton(
                                        onPressed: _isLoading
                                            ? null
                                            : _handleLogin,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.white,
                                          foregroundColor: const Color(
                                            0xFF0D3B6E,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 16,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              50,
                                            ),
                                          ),
                                          elevation: 8,
                                        ),
                                        child: _isLoading
                                            ? const SizedBox(
                                                height: 20,
                                                width: 20,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2.5,
                                                      color: Color(0xFF0D3B6E),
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
                                  ],
                                ),
                              ),
                            ),

                            const SizedBox(height: 28),

                            // ── Social Login Options ──────────────────────
                            Row(
                              children: [
                                Expanded(
                                  child: Divider(
                                    color: Colors.white.withValues(alpha: 0.3),
                                  ),
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 16),
                                  child: Text(
                                    'Or continue with',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Divider(
                                    color: Colors.white.withValues(alpha: 0.3),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),

                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                              ),
                              child: Row(
                                children: [
                                  // Google Button
                                  Expanded(
                                    child: _socialButton(
                                      label: 'Google',
                                      iconWidget: Container(
                                        alignment: Alignment.center,
                                        width: 24,
                                        height: 24,
                                        decoration: const BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Text(
                                          'G',
                                          style: TextStyle(
                                            color: Colors.black87,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                          ),
                                        ),
                                      ),
                                      onPressed: _isSocialLoading
                                          ? null
                                          : _signInWithGoogle,
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  // Facebook Button
                                  Expanded(
                                    child: _socialButton(
                                      label: 'Facebook',
                                      iconWidget: const Icon(
                                        Icons.facebook,
                                        color: Color(0xFF1877F2),
                                        size: 28,
                                      ),
                                      onPressed: _isSocialLoading
                                          ? null
                                          : _signInWithFacebook,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 36),

                            // Register redirect
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 4,
                              children: [
                                const Text(
                                  "Don't have an account?",
                                  style: TextStyle(color: Colors.white60),
                                ),
                                GestureDetector(
                                  onTap: () => Navigator.pushReplacementNamed(
                                    context,
                                    '/register',
                                  ),
                                  child: const Text(
                                    'Register',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      decoration: TextDecoration.underline,
                                      decorationColor: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 30),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ), // SafeArea
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white60),
      prefixIcon: Icon(icon, color: Colors.white54),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.08),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: Colors.white.withValues(alpha: 0.22),
          width: 1.2,
        ),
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

  Widget _socialButton({
    required String label,
    required Widget iconWidget,
    required VoidCallback? onPressed,
  }) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            iconWidget,
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
