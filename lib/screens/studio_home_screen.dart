import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../controllers/studio_controller.dart';
import '../models/geo_stamp_state.dart';
import '../theme/app_theme.dart';
import '../theme/lucide_icons.dart';
import '../widgets/app_icon_badge.dart';
import '../widgets/photo_crop_stage.dart';
import '../widgets/studio_ui.dart';
import 'export_dialog.dart';
import 'inspector_tabs.dart';
import 'live_camera_screen.dart';

/// Main responsive workspace for GeoStamp Studio:
/// - Desktop (`width > 920`): Obsidian 3-pane darkroom studio with 76px left
///   Lucide rail, centered canvas stage, and 384px right inspector.
/// - Mobile (`width <= 920`): Full-bleed darkroom canvas with floating frosted-
///   glass top pills, floating capsule bottom dock, and frosted slide-up sheet.
class StudioHomeScreen extends StatefulWidget {
  const StudioHomeScreen({
    super.key,
    required this.controller,
  });

  final StudioController controller;

  @override
  State<StudioHomeScreen> createState() => _StudioHomeScreenState();
}

class _StudioHomeScreenState extends State<StudioHomeScreen> {
  int _lastToastNonce = 0;

  @override
  void initState() {
    super.initState();
    _lastToastNonce = widget.controller.toastNonce;
    widget.controller.addListener(_onControllerTick);
  }

  @override
  void didUpdateWidget(covariant StudioHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerTick);
      _lastToastNonce = widget.controller.toastNonce;
      widget.controller.addListener(_onControllerTick);
    }
  }

  void _onControllerTick() {
    if (!mounted) return;
    final ctrl = widget.controller;
    if (ctrl.toastNonce != _lastToastNonce) {
      _lastToastNonce = ctrl.toastNonce;
      final msg = ctrl.toastMessage;
      if (msg != null && msg.isNotEmpty) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(msg),
              duration: const Duration(milliseconds: 2400),
            ),
          );
      }
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerTick);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final st = ctrl.state;
        final c = context.geoColors;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth > 920;

            return Scaffold(
              backgroundColor: c.bg,
              body: Stack(
                fit: StackFit.expand,
                children: [
                  SafeArea(
                    child: isDesktop
                        ? Column(
                            children: [
                              _TopHeaderBar(
                                controller: ctrl,
                                isDesktop: true,
                              ),
                              Expanded(
                                child: _buildDesktopWorkspace(
                                  context,
                                  ctrl,
                                  st,
                                  c,
                                ),
                              ),
                            ],
                          )
                        : _buildMobileWorkspace(
                            context,
                            ctrl,
                            st,
                            c,
                            constraints.maxHeight,
                          ),
                  ),
                  if (!isDesktop && st.cameraMode)
                    Positioned.fill(
                      child: LiveCameraScreen(
                        controller: ctrl,
                        onClose: () => ctrl.setCameraMode(false),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDesktopWorkspace(
    BuildContext context,
    StudioController ctrl,
    GeoStampProjectState st,
    GeoThemeColors c,
  ) {
    return Row(
      children: [
        _DesktopToolRail(
          activeTool: ctrl.activeTool,
          cameraMode: st.cameraMode,
          onCameraTap: () => ctrl.setCameraMode(!st.cameraMode),
          onToolTap: (tool) {
            if (st.cameraMode) ctrl.setCameraMode(false);
            ctrl.selectTool(tool, openMobileSheet: false);
          },
        ),
        Expanded(
          child: _CanvasStageColumn(
            controller: ctrl,
            isDesktop: true,
          ),
        ),
        Container(
          width: 384,
          decoration: BoxDecoration(
            color: c.panel,
            border: Border(left: BorderSide(color: c.border)),
          ),
          child: Column(
            children: [
              _DesktopInspectorHeader(tool: ctrl.activeTool),
              Expanded(
                child: InspectorTabBody(
                  controller: ctrl,
                  tool: ctrl.activeTool,
                  compactCrop: false,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMobileWorkspace(
    BuildContext context,
    StudioController ctrl,
    GeoStampProjectState st,
    GeoThemeColors c,
    double totalHeight,
  ) {
    final sheetOpen = ctrl.mobileSheetOpen;
    final isCropTool = ctrl.activeTool == InspectorTool.crop;
    final maxSheetHeight = isCropTool
        ? 142.0
        : math.max(220.0, math.min(350.0, totalHeight * 0.42));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
          child: _MobileFrostedTopBar(controller: ctrl),
        ),
        Expanded(
          child: _CanvasStageColumn(
            controller: ctrl,
            isDesktop: false,
          ),
        ),
        if (sheetOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
            child: FrostedGlassBox(
              borderRadius: BorderRadius.circular(20),
              backgroundColor: c.panel.withValues(alpha: 0.94),
              borderColor: c.borderStrong,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxSheetHeight),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MobileSheetHeader(
                      tool: ctrl.activeTool,
                      onDone: ctrl.closeMobileSheet,
                    ),
                    Flexible(
                      child: InspectorTabBody(
                        controller: ctrl,
                        tool: ctrl.activeTool,
                        compactCrop: isCropTool,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
          child: _MobileFloatingDock(
            activeTool: ctrl.activeTool,
            cameraMode: st.cameraMode,
            hasActiveSheet: sheetOpen,
            onCameraTap: () => ctrl.setCameraMode(true),
            onToolTap: (tool) {
              if (sheetOpen && ctrl.activeTool == tool) {
                ctrl.closeMobileSheet();
              } else {
                ctrl.selectTool(tool, openMobileSheet: true);
              }
            },
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// TOP HEADER BARS (DESKTOP TOOLBAR + MOBILE FLOATING FROSTED PILLS)
// =============================================================================

class _TopHeaderBar extends StatelessWidget {
  const _TopHeaderBar({
    required this.controller,
    required this.isDesktop,
  });

  final StudioController controller;
  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final st = controller.state;
    final isDark = st.settings.themeMode == AppThemeMode.dark;
    final w = st.imageWidth > 0 ? st.imageWidth : 1080;
    final h = st.imageHeight > 0 ? st.imageHeight : 1440;

    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          const AppBrandLogo(size: 30),
          const SizedBox(width: 10),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    'GeoStamp Studio',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.25,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: c.panel2,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: c.border),
                  ),
                  child: Text(
                    '$w × $h',
                    style: TextStyle(
                      color: c.muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StudioIconButton(
            icon: isDark ? LucideIcons.sun : LucideIcons.moon,
            tooltip: isDark ? 'Switch to Daylight Light' : 'Switch to Obsidian Dark',
            size: 34,
            iconSize: 16,
            onTap: () => controller.setThemeMode(
              isDark ? AppThemeMode.light : AppThemeMode.dark,
            ),
          ),
          const SizedBox(width: 8),
          _HeaderActionButton(
            icon: LucideIcons.imagePlus,
            label: 'Upload Photo',
            isPrimary: false,
            compact: false,
            onTap: controller.pickImageFromFiles,
          ),
          const SizedBox(width: 8),
          _HeaderActionButton(
            icon: LucideIcons.download,
            label: 'Export Image',
            isPrimary: true,
            compact: false,
            onTap: () => showExportDialog(context, controller),
          ),
        ],
      ),
    );
  }
}

class _MobileFrostedTopBar extends StatelessWidget {
  const _MobileFrostedTopBar({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final isDark = controller.state.settings.themeMode == AppThemeMode.dark;

    return Row(
      children: [
        Expanded(
          child: FrostedGlassBox(
            borderRadius: BorderRadius.circular(18),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppBrandLogo(size: 26),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'GeoStamp',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        FrostedGlassBox(
          borderRadius: BorderRadius.circular(18),
          padding: const EdgeInsets.all(4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _GlassCircleIconBtn(
                icon: isDark ? LucideIcons.sun : LucideIcons.moon,
                tooltip: isDark ? 'Light Theme' : 'Dark Theme',
                onTap: () => controller.setThemeMode(
                  isDark ? AppThemeMode.light : AppThemeMode.dark,
                ),
              ),
              const SizedBox(width: 4),
              _GlassCircleIconBtn(
                icon: LucideIcons.imagePlus,
                tooltip: 'Upload Photo',
                onTap: controller.pickImageFromFiles,
              ),
              const SizedBox(width: 4),
              Material(
                color: c.accent,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: () => showExportDialog(context, controller),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.download,
                          size: 14,
                          color: c.primaryButtonInk,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Export',
                          style: TextStyle(
                            color: c.primaryButtonInk,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GlassCircleIconBtn extends StatelessWidget {
  const _GlassCircleIconBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: c.panel2.withValues(alpha: 0.7),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(icon, size: 15.5, color: c.text),
          ),
        ),
      ),
    );
  }
}

class _HeaderActionButton extends StatelessWidget {
  const _HeaderActionButton({
    required this.icon,
    required this.label,
    required this.isPrimary,
    required this.compact,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isPrimary;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final fg = isPrimary ? c.primaryButtonInk : c.text;
    return Material(
      color: isPrimary ? c.accent : c.panel2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isPrimary ? c.accent.withValues(alpha: 0.7) : c.borderStrong,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 13,
            vertical: compact ? 6.5 : 8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: compact ? 14.5 : 16, color: fg),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: compact ? 11.5 : 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// CENTER STAGE (EXIF BANNER + PHOTO CROP STAGE / CAMERA + FOOTER)
// =============================================================================

class _CanvasStageColumn extends StatelessWidget {
  const _CanvasStageColumn({
    required this.controller,
    required this.isDesktop,
  });

  final StudioController controller;
  final bool isDesktop;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final st = controller.state;
    final w = st.imageWidth > 0 ? st.imageWidth : 1080;
    final h = st.imageHeight > 0 ? st.imageHeight : 1440;
    final name = st.imageName ?? 'Sample Canvas';
    final cropActive = !st.cameraMode &&
        controller.activeTool == InspectorTool.crop &&
        (isDesktop || controller.mobileSheetOpen);

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.2),
          radius: 1.0,
          colors: [c.stageStart, c.stageEnd],
        ),
      ),
      child: Column(
        children: [
          if (controller.showExifBanner)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: c.accentSoft,
                border: Border(bottom: BorderSide(color: c.borderStrong)),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.sparkles, size: 15, color: c.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _exifBannerText(controller),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.text,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: controller.applyDetectedExifToProject,
                    style: TextButton.styleFrom(
                      backgroundColor: c.accentStrong,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(LucideIcons.refreshCw, size: 13),
                    label: const Text(
                      'Sync Map & Weather',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: controller.dismissExifBanner,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: Icon(LucideIcons.x, size: 15, color: c.muted),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: (isDesktop && st.cameraMode)
                ? LiveCameraScreen(
                    controller: controller,
                    onClose: () => controller.setCameraMode(false),
                  )
                : PhotoCropStage(
                    state: st,
                    decodedSource: controller.decodedSource,
                    mapThumbImage: controller.mapThumbImage,
                    brandIconImage: controller.brandIconImage,
                    stampIcons: controller.stampIcons,
                    cropMode: cropActive,
                    stagePadding: isDesktop ? 22.0 : 8.0,
                    onCropChanged: controller.updateCropRect,
                    onTapUpload: controller.pickImageFromFiles,
                    onFileDropped: (bytes, filename) =>
                        controller.loadImageBytes(bytes, filename),
                    onZoomChanged: controller.setViewportZoom,
                  ),
          ),
          if (isDesktop)
            Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: c.panel,
                border: Border(top: BorderSide(color: c.border)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.success,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      '$name • $w × $h px',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.muted,
                        fontSize: 11,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      st.statusMessage ?? 'Ready',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: TextStyle(color: c.muted, fontSize: 11),
                    ),
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
              child: Row(
                children: [
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.success,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '$name • $w×$h • ${st.statusMessage ?? 'Ready'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.muted,
                        fontSize: 10,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _exifBannerText(StudioController ctrl) {
    final exif = ctrl.detectedExif;
    if (exif == null) return 'EXIF metadata detected.';
    final parts = <String>[];
    if (exif.lat != null && exif.lon != null) {
      parts.add(
        'GPS (${exif.lat!.toStringAsFixed(4)}, ${exif.lon!.toStringAsFixed(4)})',
      );
    }
    if (exif.dateTimeOriginal != null) {
      parts.add('Date (${exif.dateTimeOriginal})');
    }
    return parts.isEmpty
        ? 'EXIF metadata detected.'
        : 'EXIF found: ${parts.join(' • ')}';
  }
}

// =============================================================================
// TOOL DEFINITIONS, DESKTOP LEFT RAIL, INSPECTOR HEADER & MOBILE FLOATING DOCK
// =============================================================================

typedef _ToolMeta = ({
  InspectorTool tool,
  String label,
  String title,
  IconData icon,
});

const List<_ToolMeta> _kStudioTools = <_ToolMeta>[
  (
    tool: InspectorTool.crop,
    label: 'Crop',
    title: 'Crop & Rotate',
    icon: LucideIcons.crop,
  ),
  (
    tool: InspectorTool.map,
    label: 'Map',
    title: 'Map & Place',
    icon: LucideIcons.mapPin,
  ),
  (
    tool: InspectorTool.stamp,
    label: 'Stamp',
    title: 'Stamp Style',
    icon: LucideIcons.stamp,
  ),
  (
    tool: InspectorTool.env,
    label: 'Env',
    title: 'Weather & Sensors',
    icon: LucideIcons.cloudSun,
  ),
  (
    tool: InspectorTool.exif,
    label: 'EXIF',
    title: 'EXIF Editor',
    icon: LucideIcons.aperture,
  ),
  (
    tool: InspectorTool.settings,
    label: 'Settings',
    title: 'Settings',
    icon: LucideIcons.settings2,
  ),
];

_ToolMeta _metaForTool(InspectorTool tool) {
  return _kStudioTools.firstWhere((e) => e.tool == tool);
}

class _DesktopToolRail extends StatelessWidget {
  const _DesktopToolRail({
    required this.activeTool,
    required this.cameraMode,
    required this.onCameraTap,
    required this.onToolTap,
  });

  final InspectorTool activeTool;
  final bool cameraMode;
  final VoidCallback onCameraTap;
  final ValueChanged<InspectorTool> onToolTap;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Container(
      width: 76,
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(right: BorderSide(color: c.border)),
      ),
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        children: [
          _RailTile(
            icon: LucideIcons.camera,
            label: 'Camera',
            active: cameraMode,
            isHighlight: true,
            onTap: onCameraTap,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            child: Divider(height: 1, color: c.border),
          ),
          for (final item in _kStudioTools) ...[
            _RailTile(
              icon: item.icon,
              label: item.label,
              active: !cameraMode && activeTool == item.tool,
              onTap: () => onToolTap(item.tool),
            ),
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }
}

class _RailTile extends StatelessWidget {
  const _RailTile({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.isHighlight = false,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final bool isHighlight;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final fg = active
        ? c.accent
        : isHighlight
            ? c.titleColor
            : c.muted;

    return Material(
      color: active ? c.accentSoft : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: active ? c.accent.withValues(alpha: 0.65) : Colors.transparent,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: fg),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: fg,
                  fontSize: 10.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DesktopInspectorHeader extends StatelessWidget {
  const _DesktopInspectorHeader({required this.tool});

  final InspectorTool tool;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final meta = _metaForTool(tool);
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: c.panel,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: c.accentSoft,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(meta.icon, size: 14.5, color: c.accent),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              meta.title,
              style: TextStyle(
                color: c.text,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileFloatingDock extends StatelessWidget {
  const _MobileFloatingDock({
    required this.activeTool,
    required this.cameraMode,
    required this.hasActiveSheet,
    required this.onCameraTap,
    required this.onToolTap,
  });

  final InspectorTool activeTool;
  final bool cameraMode;
  final bool hasActiveSheet;
  final VoidCallback onCameraTap;
  final ValueChanged<InspectorTool> onToolTap;

  @override
  Widget build(BuildContext context) {
    return FrostedGlassBox(
      borderRadius: BorderRadius.circular(24),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: _MobileDockItem(
              icon: LucideIcons.camera,
              label: 'Camera',
              active: cameraMode,
              isCameraButton: true,
              onTap: onCameraTap,
            ),
          ),
          for (final t in _kStudioTools)
            Expanded(
              child: _MobileDockItem(
                icon: t.icon,
                label: t.label,
                active: !cameraMode && hasActiveSheet && activeTool == t.tool,
                onTap: () => onToolTap(t.tool),
              ),
            ),
        ],
      ),
    );
  }
}

class _MobileDockItem extends StatelessWidget {
  const _MobileDockItem({
    required this.icon,
    required this.label,
    required this.active,
    this.isCameraButton = false,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final bool isCameraButton;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final fg = active
        ? c.accent
        : isCameraButton
            ? c.titleColor
            : c.muted;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: active ? c.accentSoft : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, size: 18.5, color: fg),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 9.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileSheetHeader extends StatelessWidget {
  const _MobileSheetHeader({
    required this.tool,
    required this.onDone,
  });

  final InspectorTool tool;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final meta = _metaForTool(tool);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 7, 12, 7),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34,
            height: 3.5,
            margin: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(
              color: c.borderStrong,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Row(
            children: [
              Icon(meta.icon, size: 15, color: c.accent),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  meta.title,
                  style: TextStyle(
                    color: c.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Material(
                color: c.accent,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: onDone,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.check,
                          size: 13.5,
                          color: c.primaryButtonInk,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Done',
                          style: TextStyle(
                            color: c.primaryButtonInk,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
