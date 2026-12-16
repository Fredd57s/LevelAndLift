import 'package:flutter/material.dart';

import '../navigation/app_routes.dart';

class CustomNavBar extends StatelessWidget {
  final int currentIndex;
  final bool isTopLevel;
  final bool referenceStyle;
  final Future<bool> Function()? beforeNavigate;

  const CustomNavBar({
    super.key,
    required this.currentIndex,
    this.isTopLevel = true,
    this.referenceStyle = false,
    this.beforeNavigate,
  }) : assert(
  currentIndex >= 0 && currentIndex < 5,
  );

  Future<void> _navigate(BuildContext context, int index) async {
    if (index == currentIndex && isTopLevel) return;
    if (beforeNavigate != null && !await beforeNavigate!()) return;
    if (!context.mounted) return;

    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.tabs[index],
          (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    const icons = [
      Icons.home_filled,
      Icons.assignment_outlined,
      Icons.bar_chart,
      Icons.person_outline,
      Icons.auto_awesome,
    ];

    const labels = [
      'Inicio',
      'Misiones',
      'Progreso',
      'Atleta',
      'IA',
    ];

    return SafeArea(
      child: Container(
        margin: EdgeInsets.only(
          left: referenceStyle ? 37 : 24,
          right: referenceStyle ? 23 : 24,
          bottom: 23,
        ),
        padding: EdgeInsets.symmetric(
          vertical: referenceStyle ? 10 : 12,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFF2D2D44),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 15,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: List.generate(
            labels.length,
                (index) => Flexible(
              child: HoverNavItem(
                muted: referenceStyle,
                icon: icons[index],
                label: labels[index],
                isActive: currentIndex == index,
                onTap: () => _navigate(context, index),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HoverNavItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;
  final bool muted;

  const HoverNavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
    this.muted = false,
  });

  @override
  State<HoverNavItem> createState() => _HoverNavItemState();
}

class _HoverNavItemState extends State<HoverNavItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final highlight = widget.isActive || _isHovered;

    return Semantics(
      label: widget.label,
      button: true,
      selected: widget.isActive,
      child: Tooltip(
        excludeFromSemantics: true,
        message: widget.label,
        preferBelow: false,
        verticalOffset: 24,
        child: MouseRegion(
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          cursor: SystemMouseCursors.click,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: widget.onTap,
            child: Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: highlight && !widget.muted
                    ? Colors.deepPurpleAccent.withValues(alpha: 0.2)
                    : Colors.transparent,
              ),
              child: Icon(
                widget.icon,
                color: widget.muted
                    ? const Color(0xFFBCBAC6)
                    : highlight
                    ? Colors.deepPurpleAccent
                    : Colors.white70,
                size: widget.muted ? 24 : 28,
              ),
            ),
          ),
        ),
      ),
    );
  }
}