import 'package:flutter/material.dart';

import '../theme/admin_portal_theme.dart';

/// Responsive visual frame for the existing, role-checked management sign-in.
class AdminPortalSignIn extends StatelessWidget {
  const AdminPortalSignIn({super.key, required this.form});

  final Widget form;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AdminPortalTheme.lightTheme,
      child: Scaffold(
        backgroundColor: AdminPortalTheme.background,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 800;
              final padding = wide ? 32.0 : 16.0;
              final formPanel = Padding(
                padding: EdgeInsets.all(wide ? 44 : 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Management sign in',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            color: AdminPortalTheme.ink,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'For establishment owners and authorized tourism staff.',
                      style: TextStyle(color: AdminPortalTheme.muted),
                    ),
                    const SizedBox(height: 28),
                    form,
                  ],
                ),
              );
              final brandPanel = _BrandPanel(expanded: wide);
              return SingleChildScrollView(
                padding: EdgeInsets.all(padding),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - 2 * padding)
                        .clamp(0.0, double.infinity)
                        .toDouble(),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: wide ? 1040 : 540),
                      child: Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: AdminPortalTheme.border),
                          borderRadius: BorderRadius.circular(30),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x15274D81),
                              blurRadius: 40,
                              offset: Offset(0, 18),
                            ),
                          ],
                        ),
                        child: wide
                            ? Row(
                                children: [
                                  Expanded(child: brandPanel),
                                  Expanded(child: formPanel),
                                ],
                              )
                            : Column(children: [brandPanel, formPanel]),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel({required this.expanded});

  final bool expanded;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(minHeight: expanded ? 460 : 174),
      decoration: const BoxDecoration(gradient: AdminPortalTheme.gradient),
      child: Stack(
        children: [
          Positioned(
            right: expanded ? -72 : -36,
            bottom: expanded ? -114 : -148,
            child: ExcludeSemantics(
              child: Icon(
                Icons.explore_outlined,
                size: expanded ? 380 : 300,
                color: const Color(0x35FFFFFF),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(expanded ? 44 : 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.explore_rounded,
                  color: Colors.white,
                  size: 36,
                ),
                SizedBox(height: expanded ? 50 : 18),
                const Text(
                  'SAMAL NAV',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    height: 1.12,
                  ),
                ),
                if (expanded) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Secure access for establishment owners and tourism staff.',
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
