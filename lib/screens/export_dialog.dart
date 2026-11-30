import 'package:material_ui/material_ui.dart';

import '../controllers/studio_controller.dart';
import '../models/geo_stamp_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_icon_badge.dart';

/// Shows the root-level Export Image modal with `JPG + Full EXIF`,
/// `PNG Lossless`, and `JPG Privacy Clean` export targets.
Future<void> showExportDialog(
  BuildContext context,
  StudioController controller,
) {
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
    builder: (dialogContext) => _ExportDialog(controller: controller),
  );
}

class _ExportDialog extends StatelessWidget {
  const _ExportDialog({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final st = controller.state;
    final w = st.imageWidth > 0 ? st.imageWidth : 1080;
    final h = st.imageHeight > 0 ? st.imageHeight : 1440;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: c.modalBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: c.borderStrong),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Export Image',
                          style: TextStyle(
                            color: c.titleColor,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$w × $h px • Full-resolution renderer',
                          style: TextStyle(
                            color: c.muted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Close',
                    style: IconButton.styleFrom(
                      backgroundColor: c.panel2,
                      side: BorderSide(color: c.borderStrong),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const AppIconBadge(
                      iconName: 'close',
                      size: 16,
                      fallbackIcon: Icons.close,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: c.border),
              const SizedBox(height: 10),
              _ExportOptionTile(
                iconName: 'export',
                fallbackIcon: Icons.photo_camera_back_outlined,
                title: 'JPG + Full EXIF',
                subtitle:
                    'Full-resolution JPEG with visual stamp & GPS/EXIF headers',
                onTap: () {
                  Navigator.of(context).pop();
                  controller.exportPhoto(ExportTarget.jpgExif);
                },
              ),
              const SizedBox(height: 8),
              _ExportOptionTile(
                iconName: 'export-png',
                fallbackIcon: Icons.high_quality_outlined,
                title: 'PNG Lossless',
                subtitle: 'Uncompressed lossless stamped PNG export (no EXIF)',
                onTap: () {
                  Navigator.of(context).pop();
                  controller.exportPhoto(ExportTarget.pngLossless);
                },
              ),
              const SizedBox(height: 8),
              _ExportOptionTile(
                iconName: 'export-privacy',
                fallbackIcon: Icons.shield_outlined,
                title: 'JPG Privacy Clean',
                subtitle:
                    'Visual stamp burned in, all hidden EXIF/GPS metadata stripped',
                onTap: () {
                  Navigator.of(context).pop();
                  controller.exportPhoto(ExportTarget.jpgPrivacy);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExportOptionTile extends StatelessWidget {
  const _ExportOptionTile({
    required this.iconName,
    required this.fallbackIcon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String iconName;
  final IconData fallbackIcon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Material(
      color: c.inputBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: c.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        hoverColor: c.accentSoft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: AppIconBadge(
                  iconName: iconName,
                  size: 26,
                  fallbackIcon: fallbackIcon,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: c.titleColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: c.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
