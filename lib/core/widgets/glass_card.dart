import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:msm_books/core/theme/app_theme.dart';

/// Deep obsidian backdrop (#060A0E -> #0B1218 -> #06090D) with emerald and
/// champagne-gold ambient radial glow matching Theme #1 (Royal Emerald & Gold).
class PremiumBackdrop extends StatelessWidget {
  const PremiumBackdrop({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                palette.canvas,
                const Color(0xFF0B1218),
                const Color(0xFF06090D),
              ],
            ),
          ),
        ),
        IgnorePointer(
          child: Stack(
            children: [
              Positioned(
                top: -120,
                left: -90,
                child: _AmbientOrb(
                  size: 380,
                  color: palette.emeraldAccent.withValues(alpha: 0.16),
                ),
              ),
              Positioned(
                bottom: -140,
                right: -80,
                child: _AmbientOrb(
                  size: 420,
                  color: palette.goldAccent.withValues(alpha: 0.14),
                ),
              ),
            ],
          ),
        ),
        child,
      ],
    );
  }
}

class _AmbientOrb extends StatelessWidget {
  const _AmbientOrb({
    required this.size,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            color,
            color.withValues(alpha: 0.0),
          ],
        ),
      ),
    );
  }
}

/// Windows 12 Fluent Acrylic Glassmorphic card featuring backdrop blur,
/// frosted dark acrylic fill, and a 1px top-specular gradient catch-light border.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.borderRadius = 22,
    this.blurSigma = 22,
    this.highlighted = false,
    this.highlightColor,
    this.padding,
    this.margin,
    this.onTap,
  });

  final Widget child;
  final double borderRadius;
  final double blurSigma;
  final bool highlighted;
  final Color? highlightColor;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final radius = BorderRadius.circular(borderRadius);
    final accent = highlightColor ?? palette.goldAccent;

    Widget content = CustomPaint(
      foregroundPainter: _SpecularBorderPainter(
        borderRadius: borderRadius,
        highlighted: highlighted,
        accent: accent,
        emerald: palette.emeraldAccent,
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: highlighted
                ? const [
                    Color(0xCC1E2C37),
                    Color(0xAA101921),
                  ]
                : const [
                    Color(0xB818232C),
                    Color(0x990C1218),
                  ],
          ),
        ),
        child:
            padding != null ? Padding(padding: padding!, child: child) : child,
      ),
    );

    if (onTap != null) {
      content = Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          splashColor: accent.withValues(alpha: 0.12),
          highlightColor: Colors.white.withValues(alpha: 0.05),
          onTap: onTap,
          child: content,
        ),
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      transform: highlighted
          ? Matrix4.translationValues(0, -2, 0)
          : Matrix4.identity(),
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: highlighted ? 0.56 : 0.42),
            blurRadius: highlighted ? 34 : 24,
            offset: Offset(0, highlighted ? 14 : 9),
          ),
          if (highlighted)
            BoxShadow(
              color: accent.withValues(alpha: 0.14),
              blurRadius: 24,
              spreadRadius: -2,
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: content,
        ),
      ),
    );
  }
}

class _SpecularBorderPainter extends CustomPainter {
  const _SpecularBorderPainter({
    required this.borderRadius,
    required this.highlighted,
    required this.accent,
    required this.emerald,
  });

  final double borderRadius;
  final bool highlighted;
  final Color accent;
  final Color emerald;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.5),
      Radius.circular(borderRadius),
    );

    final gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      stops: const [0.0, 0.32, 0.74, 1.0],
      colors: highlighted
          ? [
              Colors.white.withValues(alpha: 0.40),
              accent.withValues(alpha: 0.65),
              Colors.white.withValues(alpha: 0.10),
              emerald.withValues(alpha: 0.38),
            ]
          : [
              Colors.white.withValues(alpha: 0.28),
              accent.withValues(alpha: 0.32),
              Colors.white.withValues(alpha: 0.06),
              emerald.withValues(alpha: 0.18),
            ],
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = highlighted ? 1.25 : 1.0
      ..shader = gradient.createShader(rect);

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _SpecularBorderPainter oldDelegate) {
    return oldDelegate.highlighted != highlighted ||
        oldDelegate.borderRadius != borderRadius ||
        oldDelegate.accent != accent ||
        oldDelegate.emerald != emerald;
  }
}

/// Builds a glass-themed [PopupMenuItem] with a tinted square icon badge so
/// three-dot action menus match MsmBooks' Royal Emerald & Gold aesthetic.
PopupMenuItem<String> buildStyledPopupItem({
  required String value,
  required IconData icon,
  required String label,
  required Color accentColor,
  bool isDestructive = false,
}) {
  final textColor = isDestructive ? accentColor : const Color(0xFFF5F1E8);
  return PopupMenuItem<String>(
    value: value,
    height: 42,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: accentColor.withValues(alpha: 0.28),
            ),
          ),
          child: Icon(icon, size: 16, color: accentColor),
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
      ],
    ),
  );
}
