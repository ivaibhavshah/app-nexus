import 'package:flutter/material.dart';

class NexusColors {
  static const bgRoot = Color(0xFF0B0F17);
  static const bgSidebar = Color(0xFF0F1522);
  static const bgCard = Color(0xFF141C2C);
  static const bgCardHover = Color(0xFF1A2438);
  static const bgInput = Color(0xFF0D131F);
  static const border = Color(0xFF232F46);
  static const textPrimary = Color(0xFFF1F5F9);
  static const textSecondary = Color(0xFF94A3B8);
  static const textMuted = Color(0xFF64748B);
  static const accent = Color(0xFF6366F1);
  static const accentHover = Color(0xFF818CF8);
  static const cyan = Color(0xFF22D3EE);
  static const green = Color(0xFF10B981);
  static const amber = Color(0xFFF59E0B);
  static const red = Color(0xFFEF4444);
}

class NexusCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  const NexusCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.borderColor,
    this.backgroundColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final container = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? NexusColors.bgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor ?? NexusColors.border),
      ),
      child: child,
    );
    if (onTap == null) return container;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: container),
    );
  }
}

class NexusButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary;
  final bool danger;
  final bool small;

  const NexusButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.primary = false,
    this.danger = false,
    this.small = false,
  });

  @override
  Widget build(BuildContext context) {
    final bg = primary
        ? NexusColors.accent
        : danger
            ? NexusColors.red.withValues(alpha: 0.14)
            : const Color(0xFF1A2336);
    final borderCol = primary
        ? NexusColors.accent
        : danger
            ? NexusColors.red.withValues(alpha: 0.35)
            : NexusColors.border;
    final fg = primary
        ? Colors.white
        : danger
            ? const Color(0xFFFCA5A5)
            : NexusColors.textPrimary;

    return Opacity(
      opacity: onPressed == null ? 0.5 : 1.0,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(small ? 7 : 9),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: small ? 10 : 14, vertical: small ? 6 : 9),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(small ? 7 : 9),
            border: Border.all(color: borderCol),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: small ? 13 : 15, color: fg),
                if (label.isNotEmpty) const SizedBox(width: 6),
              ],
              if (label.isNotEmpty)
                Text(label, style: TextStyle(color: fg, fontSize: small ? 12 : 13, fontWeight: FontWeight.w500)),
            ],
          ),
        ),
      ),
    );
  }
}

class NexusPill extends StatelessWidget {
  final String text;
  final Color? dotColor;
  final Color? textColor;

  const NexusPill({super.key, required this.text, this.dotColor, this.textColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: NexusColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dotColor != null) ...[
            Container(width: 7, height: 7, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
            const SizedBox(width: 6),
          ],
          Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: textColor ?? NexusColors.textSecondary)),
        ],
      ),
    );
  }
}

class NexusCatChip extends StatelessWidget {
  final String label;
  final Color? dotColor;
  final String? extra;
  final Color? extraColor;
  final bool active;
  final VoidCallback onTap;

  const NexusCatChip({
    super.key,
    required this.label,
    this.dotColor,
    this.extra,
    this.extraColor,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: active ? NexusColors.accent.withValues(alpha: 0.18) : NexusColors.bgCard,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: active ? NexusColors.accent : NexusColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dotColor != null) ...[
                Container(width: 8, height: 8, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
                const SizedBox(width: 7),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  color: active ? NexusColors.textPrimary : NexusColors.textSecondary,
                ),
              ),
              if (extra != null) ...[
                const SizedBox(width: 5),
                Text(extra!, style: TextStyle(fontSize: 11.5, color: extraColor ?? NexusColors.cyan)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class NexusProgressBar extends StatelessWidget {
  final String label;
  final String valueText;
  final double progress;

  const NexusProgressBar({super.key, required this.label, required this.valueText, required this.progress});

  @override
  Widget build(BuildContext context) {
    final pct = progress.clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 12, color: NexusColors.textSecondary)),
            Text(valueText, style: const TextStyle(fontSize: 12, color: NexusColors.textPrimary)),
          ],
        ),
        const SizedBox(height: 5),
        Container(
          height: 8,
          width: double.infinity,
          decoration: BoxDecoration(
            color: NexusColors.bgInput,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: NexusColors.border),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: pct,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: const LinearGradient(colors: [NexusColors.accent, NexusColors.cyan]),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
