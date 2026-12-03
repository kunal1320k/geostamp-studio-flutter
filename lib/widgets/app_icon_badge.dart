import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/lucide_icons.dart';

/// Displays the GeoStamp Studio launcher app icon (`assets/icons/main-app-icon.png`)
/// inside a crisp rounded container for top-bar branding.
class AppBrandLogo extends StatelessWidget {
  const AppBrandLogo({
    super.key,
    this.size = 30.0,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final radius = BorderRadius.circular((size * 0.28).clamp(6.0, 12.0));

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF09090B),
        borderRadius: radius,
        border: Border.all(color: c.borderStrong, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: c.accent.withValues(alpha: 0.22),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular((size * 0.28 - 1).clamp(5.0, 11.0)),
        child: Image.asset(
          'assets/icons/main-app-icon.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.high,
          errorBuilder: (_, _, _) => Center(
            child: Icon(
              LucideIcons.stamp,
              size: size * 0.58,
              color: c.accent,
            ),
          ),
        ),
      ),
    );
  }
}
