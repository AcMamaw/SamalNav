import 'dart:ui';

import 'package:flutter/material.dart';

import '../../config/routes.dart';
import '../../theme/palette.dart';

class _LandingLogo extends StatelessWidget {
  const _LandingLogo();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Samal Nav',
      image: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.navigation_rounded, color: Colors.white, size: 24),
          SizedBox(width: 8),
          Flexible(
            child: Text(
              'SamalNav',
              softWrap: true,
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class MainLandingPage extends StatelessWidget {
  const MainLandingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppPalette.landingMidnight,
      body: SingleChildScrollView(
        child: Column(
          children: [
            _buildHero(context),
            _buildConnectionsSection(context),
            _buildAboutSection(),
            SafeArea(top: false, child: _buildFooter(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildHero(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 380;
    final short = MediaQuery.sizeOf(context).height < 650;
    final horizontalPadding = compact ? 20.0 : 28.0;

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/images/landing_samal_golden_hour.png',
              key: const ValueKey('landing-hero-image'),
              fit: BoxFit.cover,
              alignment: const Alignment(-0.22, 0),
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) =>
                  const ColoredBox(color: AppPalette.landingBlue),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x55061020),
                    Color(0x180A1B2B),
                    Color(0xA60D1B2A),
                    AppPalette.landingMidnight,
                  ],
                  stops: [0, 0.3, 0.6, 1],
                ),
              ),
            ),
          ),
          SafeArea(
            child: IntrinsicHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      14,
                      horizontalPadding,
                      12,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        const _LandingLogo(),
                        IconButton.filledTonal(
                          tooltip: 'Sign in',
                          style: IconButton.styleFrom(
                            foregroundColor: Colors.white,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.18,
                            ),
                          ),
                          onPressed: () =>
                              Navigator.pushNamed(context, AppRoutes.login),
                          icon: const Icon(Icons.person_rounded),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          16,
                          horizontalPadding,
                          short ? 20 : 36,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(
                                'Explore\nSamal\nIsland',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: compact || short ? 42 : 52,
                                  fontWeight: FontWeight.w900,
                                  height: 1.05,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Life is all about the journey â€” discover your paradise here.',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 15,
                                height: 1.45,
                              ),
                            ),
                            SizedBox(height: short ? 20 : 30),
                            ElevatedButton(
                              onPressed: () =>
                                  Navigator.pushNamed(context, AppRoutes.home),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppPalette.landingBlue,
                                minimumSize: const Size.fromHeight(52),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                  horizontal: 14,
                                ),
                                elevation: 5,
                                shape: const StadiumBorder(),
                                textStyle: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              child: const Text('Get Started'),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton(
                              onPressed: () =>
                                  Navigator.pushNamed(context, AppRoutes.login),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                minimumSize: const Size.fromHeight(52),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                  horizontal: 14,
                                ),
                                side: const BorderSide(
                                  color: Colors.white70,
                                  width: 1.5,
                                ),
                                shape: const StadiumBorder(),
                                textStyle: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              child: const Text('Login Account'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAboutSection() {
    return Stack(
      children: [
        // Background Image
        Positioned.fill(
          child: Image.asset(
            'assets/images/landing_samal_golden_hour.png',
            fit: BoxFit.cover,
            alignment: const Alignment(0.15, 0),
            excludeFromSemantics: true,
            errorBuilder: (context, error, stackTrace) =>
                const ColoredBox(color: AppPalette.landingSurface),
          ),
        ),
        // Dark Overlay
        Positioned.fill(
          child: Container(
            color: AppPalette.landingSurface.withValues(alpha: 0.76),
          ),
        ),
        // Content
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 80),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                'About SamalNav',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'SamalNav is your ultimate companion for exploring the beautiful Island Garden City of Samal. Whether you are looking for the fastest ferry, the best resorts, or a local guide, we connect you to everything the island has to offer in one seamless experience.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 16,
                  height: 1.8,
                ),
              ),
              const SizedBox(height: 30),

              // Developer Contacts
              const Text(
                'Contact the Developers',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _socialIcon(Icons.facebook),
                  const SizedBox(width: 24),
                  _socialIcon(
                    Icons.camera_alt_outlined,
                  ), // Placeholder for Instagram
                  const SizedBox(width: 24),
                  _socialIcon(Icons.email_rounded),
                ],
              ),
              const SizedBox(height: 40),

              // A decorative line or element
              Container(
                width: 60,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF42A5F5),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _socialIcon(IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
      ),
      child: Icon(icon, color: Colors.white, size: 24),
    );
  }

  Widget _buildConnectionsSection(BuildContext context) {
    final viewport = MediaQuery.sizeOf(context).width;
    final compact = viewport < 420;
    final inset = compact ? 16.0 : 28.0;
    final gap = compact ? 12.0 : 20.0;
    final availableWidth = viewport - inset * 2;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 24;
    final cardWidth = largeText
        ? availableWidth.clamp(0.0, 340.0).toDouble()
        : ((availableWidth - gap) / 2).clamp(0.0, 165.0).toDouble();

    return Stack(
      children: [
        // Background Image
        Positioned.fill(
          child: Image.asset(
            'assets/images/landing_samal_golden_hour.png',
            fit: BoxFit.cover,
            alignment: const Alignment(0.35, 0.1),
            excludeFromSemantics: true,
            errorBuilder: (context, error, stackTrace) =>
                const ColoredBox(color: AppPalette.landingSurface),
          ),
        ),
        // Dark Gradient Overlay
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppPalette.landingSurface.withValues(alpha: 0.75),
                  AppPalette.landingMidnight.withValues(alpha: 0.86),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
        ),
        // Content
        Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(
            horizontal: inset,
            vertical: compact ? 48 : 80,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                'Our Connections',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Everything you need for a perfect getaway.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 16),
              ),
              const SizedBox(height: 40),

              // Grid of features
              Wrap(
                alignment: WrapAlignment.center,
                spacing: gap,
                runSpacing: gap,
                children: [
                  _featureCard(
                    cardWidth,
                    Icons.directions_boat_rounded,
                    'Island Routes',
                    'Explore route and transit information for your trip.',
                  ),
                  _featureCard(
                    cardWidth,
                    Icons.hotel_rounded,
                    'Resorts & Stays',
                    'Discover the best places to relax on the island.',
                  ),
                  _featureCard(
                    cardWidth,
                    Icons.map_rounded,
                    'Trip Planning',
                    'Organize a visit around destinations that interest you.',
                  ),
                  _featureCard(
                    cardWidth,
                    Icons.restaurant_rounded,
                    'Local Cuisine',
                    'Discover top-rated restaurants and eateries.',
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _featureCard(
    double width,
    IconData icon,
    String title,
    String subtitle,
  ) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          width: width,
          padding: const EdgeInsets.all(16),
          constraints: const BoxConstraints(minHeight: 220),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.white.withValues(alpha: 0.35),
                Colors.white.withValues(alpha: 0.05),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.4),
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Icon(icon, color: Colors.white, size: 24),
                  ),
                  Icon(
                    Icons.arrow_outward_rounded,
                    color: Colors.white.withValues(alpha: 0.5),
                    size: 18,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Text
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 12),
              // Bottom pill
              Align(
                alignment: Alignment.bottomRight,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Flexible(
                        child: Text(
                          'Explore',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        color: Colors.white.withValues(alpha: 0.8),
                        size: 8,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 40, bottom: 20, left: 28, right: 28),
      decoration: const BoxDecoration(
        color: Color(0xFF020611), // Even darker for footer
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            children: [
              const Text(
                'Join the Community',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Create an account to save your favorite spots and plan your trips.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, fontSize: 14),
              ),
              const SizedBox(height: 30),

              // Login and registration buttons adapt to narrow viewports
              // and enlarged text without changing their authentication routes.
              LayoutBuilder(
                builder: (context, constraints) {
                  final largeText =
                      MediaQuery.textScalerOf(context).scale(16) > 24;
                  final stacked = constraints.maxWidth < 420 || largeText;
                  final buttonWidth = stacked
                      ? constraints.maxWidth
                      : (constraints.maxWidth - 16) / 2;

                  return Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 16,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: buttonWidth,
                        child: OutlinedButton(
                          onPressed: () =>
                              Navigator.pushNamed(context, AppRoutes.login),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(
                              color: Colors.white,
                              width: 1.5,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(50),
                            ),
                          ),
                          child: const Text(
                            'Log In',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: buttonWidth,
                        child: ElevatedButton(
                          onPressed: () =>
                              Navigator.pushNamed(context, AppRoutes.register),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppPalette.landingBlue,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(50),
                            ),
                          ),
                          child: const Text(
                            'Register',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),

              // â”€â”€ NEW: Management / Staff sign-in link â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
              const SizedBox(height: 20),
              TextButton(
                onPressed: () =>
                    Navigator.pushNamed(context, AppRoutes.managementLogin),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    const Icon(
                      Icons.storefront_rounded,
                      size: 16,
                      color: Colors.white54,
                    ),
                    SizedBox(
                      width: (MediaQuery.sizeOf(context).width - 104).clamp(
                        180.0,
                        520.0,
                      ),
                      child: const Text(
                        'Establishment or Admin? Management Sign In',
                        textAlign: TextAlign.center,
                        softWrap: true,
                        style: TextStyle(
                          color: Colors.white54,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 30),
              Divider(color: Colors.white.withValues(alpha: 0.1)),
              const SizedBox(height: 20),
              Wrap(
                spacing: 18,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.navigation_rounded,
                        color: Colors.white54,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'SamalNav',
                        style: TextStyle(
                          color: Colors.white54,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const Text(
                    'Â© 2026 All Rights Reserved.',
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
