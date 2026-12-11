import 'package:flutter/material.dart';

/// Keeps planning content readable on wide screens while filling mobile width.
class PlanningContentFrame extends StatelessWidget {
  const PlanningContentFrame({
    super.key,
    required this.child,
    this.maxWidth = 1040,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}
