// ignore_for_file: unused_element

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/app_role.dart';
import '../services/role_service.dart';
import 'guest_redirect_view.dart';
import '../theme/palette.dart';
import '../screens/tourist_screens/home_page.dart';
import '../screens/tourist_screens/map_page.dart';
import '../screens/tourist_screens/plan_page.dart';
import '../screens/tourist_screens/favorite_page.dart';
import '../screens/tourist_screens/profile_page.dart';

class MainNavigation extends StatefulWidget {
  final int initialIndex;
  const MainNavigation({super.key, this.initialIndex = 0});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  late int _currentIndex;
  bool _isNavVisible = true;
  Timer? _stopScrollTimer;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      RoleService.guardRoute(
        context,
        allowedRoles: const [AppRole.tourist],
      );
    });
    // Listen for map interaction state to hide/show nav on the Map tab
    MapPage.isInteracting.addListener(_onMapInteractionChanged);
  }

  void _onMapInteractionChanged() {
    // Only react when the Map tab (index 2) is active
    if (_currentIndex != 2) return;
    if (MapPage.isInteracting.value) {
      _hideNav(autoRestore: false);
    } else {
      _showNav();
    }
  }

  @override
  void dispose() {
    MapPage.isInteracting.removeListener(_onMapInteractionChanged);
    _stopScrollTimer?.cancel();
    super.dispose();
  }

  void _handleScroll(ScrollNotification notification) {
    // Only vertical scrolling triggers the hide/show logic
    if (notification.metrics.axis != Axis.vertical) return;

    if (notification is UserScrollNotification) {
      if (notification.direction == ScrollDirection.reverse) {
        // Scrolling DOWN -> hide navigation bar
        _hideNav();
      } else if (notification.direction == ScrollDirection.forward) {
        // Scrolling UP -> show navigation bar
        _showNav();
      } else if (notification.direction == ScrollDirection.idle) {
        // Stopped scrolling -> bring it back smoothly
        _scheduleAutoRestore(delay: const Duration(milliseconds: 700));
      }
    } else if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0.0;
      if (delta > 6.0) {
        // Substantial scroll down (handles desktop/mouse wheel)
        _hideNav();
      } else if (delta < -6.0) {
        // Substantial scroll up
        _showNav();
      }
    } else if (notification is ScrollEndNotification) {
      // Reached end or released finger -> restore bar after slight pause
      _scheduleAutoRestore(delay: const Duration(milliseconds: 700));
    }
  }

  void _hideNav({bool autoRestore = true}) {
    _stopScrollTimer?.cancel();
    if (_isNavVisible && mounted) {
      setState(() => _isNavVisible = false);
    }
    if (autoRestore) {
      // Safety auto-restore: if user pauses after scrolling down, restore after 1.4s
      _scheduleAutoRestore(delay: const Duration(milliseconds: 1400));
    }
  }

  void _showNav() {
    _stopScrollTimer?.cancel();
    if (!_isNavVisible && mounted) {
      setState(() => _isNavVisible = true);
    }
  }

  void _scheduleAutoRestore({required Duration delay}) {
    _stopScrollTimer?.cancel();
    _stopScrollTimer = Timer(delay, () {
      if (mounted && !_isNavVisible) {
        // If on Map tab and still interacting, do not restore yet
        if (_currentIndex == 2 && MapPage.isInteracting.value) return;
        setState(() => _isNavVisible = true);
      }
    });
  }

  static const List<_NavTab> _tabs = [
    _NavTab(inactiveIcon: Icons.home_outlined, activeIcon: Icons.home_outlined, label: 'Home'),
    _NavTab(inactiveIcon: Icons.route_outlined, activeIcon: Icons.route_outlined, label: 'Plan'),
    _NavTab(inactiveIcon: Icons.map_outlined, activeIcon: Icons.map_outlined, label: 'Map'),
    _NavTab(inactiveIcon: Icons.favorite_border_rounded, activeIcon: Icons.favorite_border_rounded, label: 'Favorite'),
    _NavTab(inactiveIcon: Icons.person_outline_rounded, activeIcon: Icons.person_outline_rounded, label: 'Profile'),
  ];



  void _onTabTapped(int index) {
    if (index == _currentIndex) return;
    
    final routes = ['/home', '/plan', '/map', '/favorite', '/profile'];
    Navigator.of(context).pushReplacementNamed(
      routes[index],
      arguments: {'isTabSwitch': true},
    );
  }

  @override
  Widget build(BuildContext context) {
    final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    final package = args?['package'] as String?;
    final destination = args?['destination'] as String?; // NEW

    final isLoggedIn = Supabase.instance.client.auth.currentUser != null;

    final pages = [
      const HomePage(),
      isLoggedIn
          ? PlanPage(package: package, preselectedDestinationName: destination)
          : const GuestRedirectView(
              title: 'Sign In Required',
              description: 'Sign in to create and save your Samal trip plans.',
            ),
      MapPage(active: _currentIndex == 2),
      isLoggedIn
          ? const FavoritePage()
          : const GuestRedirectView(
              title: 'Sign In Required',
              description: 'Sign in first to show this page and view your favorite list.',
            ),
      isLoggedIn
          ? const ProfilePage()
          : const GuestRedirectView(
              title: 'Sign In Required',
              description:
                  'Sign in to view your profile, manage your account, and update your personal information.',
            ),
    ];

    return Scaffold(
      backgroundColor: AppPalette.white,
      body: Stack(
        children: [
          // ── Scrollable Body Content (Full Height) ─────────────────
          NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              _handleScroll(notification);
              return false;
            },
            child: IndexedStack(
              index: _currentIndex,
              children: pages,
            ),
          ),

          // ── Truly Floating Navigation Pill (100% transparent behind it, no white bar) ──
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              ignoring: !_isNavVisible,
              child: AnimatedSlide(
                offset: _isNavVisible ? Offset.zero : const Offset(0, 1.8),
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeInOutCubic,
                child: AnimatedOpacity(
                  opacity: _isNavVisible ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 240),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Center(
                        heightFactor: 1.0,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(36),
                              border: Border.all(
                                color: const Color(0xFFF0F2F6),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.08),
                                  blurRadius: 22,
                                  spreadRadius: -2,
                                  offset: const Offset(0, 6),
                                ),
                                BoxShadow(
                                  color: AppPalette.deepNavy.withValues(alpha: 0.03),
                                  blurRadius: 10,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: List.generate(_tabs.length, (i) {
                                final tab = _tabs[i];
                                final isSelected = _currentIndex == i;
                                return Expanded(
                                  child: _NavItemWidget(
                                    tab: tab,
                                    isSelected: isSelected,
                                    onTap: () => _onTabTapped(i),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItemWidget extends StatefulWidget {
  final _NavTab tab;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavItemWidget({
    required this.tab,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_NavItemWidget> createState() => _NavItemWidgetState();
}

class _NavItemWidgetState extends State<_NavItemWidget> {
  bool _isHovered = false;

  // Visual styling matching reference image
  static const _activeBg = Color(0xFFEDEBFD);
  static const _activeColor = Color(0xFF5345E4);
  static const _inactiveColor = Color(0xFF718096);
  static const _hoverBg = Color(0xFFF6F7FB);

  @override
  Widget build(BuildContext context) {
    final isSelected = widget.isSelected;
    final tab = widget.tab;

    final itemColor = isSelected
        ? _activeColor
        : (_isHovered ? _activeColor : _inactiveColor);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: isSelected
                ? _activeBg
                : (_isHovered ? _hoverBg : Colors.transparent),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isSelected ? tab.activeIcon : tab.inactiveIcon,
                color: itemColor,
                size: 22,
              ),
              const SizedBox(height: 4),
              Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: itemColor,
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Data model ─────────────────────────────────────────────────────────
class _NavTab {
  final IconData inactiveIcon;
  final IconData activeIcon;
  final String label;
  const _NavTab({required this.inactiveIcon, required this.activeIcon, required this.label});
}

// ── Placeholder page ───────────────────────────────────────────────────
class _PlaceholderPage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _PlaceholderPage({required this.icon, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppPalette.white,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(26),
                decoration: const BoxDecoration(
                  color: AppPalette.iceBlue,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 48, color: AppPalette.blue),
              ),
              const SizedBox(height: 24),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppPalette.deepNavy,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppPalette.inkSoft,
                  fontSize: 16,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

