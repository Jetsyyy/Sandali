import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

/// Claymorphism surface: soft double shadow, rounded depth, subtle gradient
/// and a glossy top highlight.
class Clay extends StatelessWidget {
  final Widget child;
  final Color? color;
  final double radius;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double depth;
  final bool gloss;

  const Clay({
    super.key,
    required this.child,
    this.color,
    this.radius = 28,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.depth = 1,
    this.gloss = true,
  });

  static Color surface(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark ? const Color(0xFF242A63) : const Color(0xFFFBFAFF);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = color ?? surface(context);
    final hsl = HSLColor.fromColor(base);
    final light = hsl.withLightness((hsl.lightness + 0.07).clamp(0, 1)).toColor();
    final deep = hsl.withLightness((hsl.lightness - 0.07).clamp(0, 1)).toColor();
    final r = BorderRadius.circular(radius);
    final box = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [light, base, deep],
          stops: const [0, 0.55, 1],
        ),
        boxShadow: [
          BoxShadow(
            color: (dark ? Colors.black : const Color(0xFF5B4BC4)).withValues(alpha: dark ? 0.45 : 0.22),
            offset: Offset(0, 10 * depth),
            blurRadius: 26 * depth,
            spreadRadius: -4,
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: dark ? 0.04 : 0.9),
            offset: Offset(-4 * depth, -4 * depth),
            blurRadius: 12 * depth,
            spreadRadius: -2,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: Stack(
          children: [
            if (gloss)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 48,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withValues(alpha: dark ? 0.10 : 0.55),
                          Colors.white.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            // Inner rim light for a pillowy edge.
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: r,
                    border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.07 : 0.6), width: 1.2),
                  ),
                ),
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
    if (onTap == null) return box;
    return _Pressable(onTap: onTap!, radius: radius, child: box);
  }
}

class _Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double radius;
  const _Pressable({required this.child, required this.onTap, required this.radius});

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: const Duration(milliseconds: 120),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(widget.radius),
            onTap: widget.onTap,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Big, glossy 3D button.
class ClayButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color color;
  final Color? textColor;
  final double height;
  final bool expand;

  const ClayButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.color = SandaliColors.purple,
    this.textColor,
    this.height = 58,
    this.expand = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = textColor ?? (color.computeLuminance() > 0.5 ? SandaliColors.navy : Colors.white);
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, color: fg, size: 24), const SizedBox(width: 10)],
        Flexible(
          child: Text(label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 17)),
        ),
      ],
    );
    // The InkWell inside Clay already exposes a button with this text to
    // screen readers; no extra Semantics wrapper (it would be announced twice).
    return Opacity(
      opacity: onPressed == null ? 0.5 : 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: Clay(
          color: color,
          radius: height / 2.6,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          onTap: onPressed,
          child: content,
        ),
      ),
    );
  }
}

/// Round 3D icon button with a large tap target.
class ClayIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final Color? color;
  final double size;
  final String tooltip;

  const ClayIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.color,
    this.size = 56,
  });

  @override
  Widget build(BuildContext context) {
    final bg = color ?? Clay.surface(context);
    final fg = bg.computeLuminance() > 0.5 ? SandaliColors.navy : Colors.white;
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: size,
        height: size,
        child: Clay(
          color: bg,
          radius: size / 2,
          padding: EdgeInsets.zero,
          onTap: onPressed,
          child: Center(child: Icon(icon, color: fg, size: size * 0.45)),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(text,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            ),
            ?trailing,
          ],
        ),
      );
}
