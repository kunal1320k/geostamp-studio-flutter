import 'package:material_ui/material_ui.dart';

/// Displays a bundled dark-tile lavender icon from `assets/icons/<iconName>.png`
/// inside a crisp rounded frame with a theme-aware border and subtle shadow so
/// icons stay legible on both Lavender Dark and Lavender Light surfaces.
class AppIconBadge extends StatelessWidget {
  const AppIconBadge({
    super.key,
    required this.iconName,
    this.size = 18.0,
    this.borderRadius,
    this.padding = 0.0,
    this.fit = BoxFit.contain,
    this.fallbackIcon,
    this.backgroundColor,
    this.borderColor,
    this.showBorder = true,
    this.showShadow = true,
  });

  /// Asset base name under `assets/icons/` (without `.png` extension).
  final String iconName;

  /// Width and height of the icon tile in logical pixels.
  final double size;

  /// Optional custom corner radius; defaults to `size * 0.24` (clamped 3.5..10).
  final BorderRadius? borderRadius;

  /// Optional inner padding around the icon image.
  final double padding;

  /// Image fit mode inside the badge.
  final BoxFit fit;

  /// Optional fallback Material icon if the asset fails to load (e.g., in tests).
  final IconData? fallbackIcon;

  /// Optional custom background color behind the icon.
  final Color? backgroundColor;

  /// Optional custom border color.
  final Color? borderColor;

  /// Whether to render the subtle contrast border ring.
  final bool showBorder;

  /// Whether to render the elevation drop shadow.
  final bool showShadow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final radius =
        borderRadius ?? BorderRadius.circular((size * 0.24).clamp(3.5, 10.0));

    final effectiveBorder = borderColor ??
        (isDark
            ? const Color(0x3DC4B5FD) // rgba(196, 181, 253, 0.24)
            : const Color(0x47181030)); // rgba(24, 16, 48, 0.28)

    final effectiveBg = backgroundColor ??
        (isDark
            ? const Color(0xFF141024)
            : const Color(0xFF1A1432));

    final shadows = showShadow
        ? <BoxShadow>[
            BoxShadow(
              color: isDark
                  ? const Color(0x59000000)
                  : const Color(0x3D181030),
              blurRadius: size >= 24 ? 6.0 : 3.0,
              offset: Offset(0, size >= 24 ? 2.0 : 1.0),
            ),
            if (!isDark)
              const BoxShadow(
                color: Color(0x33FFFFFF),
                blurRadius: 0,
                spreadRadius: 0.5,
              ),
          ]
        : const <BoxShadow>[];

    final innerSize = (size - padding * 2).clamp(4.0, size);

    return Container(
      width: size,
      height: size,
      padding: padding > 0 ? EdgeInsets.all(padding) : null,
      decoration: BoxDecoration(
        color: effectiveBg,
        borderRadius: radius,
        border: showBorder
            ? Border.all(
                color: effectiveBorder,
                width: size >= 24 ? 1.15 : 0.9,
              )
            : null,
        boxShadow: shadows,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          ((radius.topLeft.x) - (showBorder ? 0.8 : 0)).clamp(2.0, 10.0),
        ),
        child: Image.asset(
          'assets/icons/$iconName.png',
          width: innerSize,
          height: innerSize,
          fit: fit,
          filterQuality: FilterQuality.medium,
          errorBuilder: (context, error, stackTrace) {
            return Center(
              child: Icon(
                fallbackIcon ?? Icons.apps_rounded,
                size: innerSize * 0.72,
                color: const Color(0xFFC4B5FD),
              ),
            );
          },
        ),
      ),
    );
  }
}
