import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../controllers/studio_controller.dart';
import '../models/geo_stamp_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_icon_badge.dart';
import '../widgets/photo_crop_stage.dart';
import 'export_dialog.dart';
import 'inspector_tabs.dart';
import 'live_camera_screen.dart';

/// Main responsive workspace for GeoStamp Studio:
/// - Desktop (`width > 920`): Top header bar + centered canvas stage + 415px
///   right inspector sidebar with Camera & 6 tool tabs.
/// - Mobile (`width <= 920`): Lightroom-style full-height canvas + bottom tool
///   dock + in-flow compact slide-up tool sheet with `Done` header.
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
                    child: Column(
                      children: [
                        _TopHeaderBar(
                          controller: ctrl,
                          isDesktop: isDesktop,
                        ),
                        Expanded(
                          child: isDesktop
                              ? _buildDesktopWorkspace(
                                  context,
                                  ctrl,
                                  st,
                                  c,
                                )
                              : _buildMobileWorkspace(
                                  context,
                                  ctrl,
                                  st,
                                  c,
                                  constraints.maxHeight,
                                ),
                        ),
                      ],
                    ),
                  ),

                  // Full-screen mobile camera overlay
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
        Expanded(
          child: _CanvasStageColumn(
            controller: ctrl,
            isDesktop: true,
          ),
        ),
        Container(
          width: 415,
          decoration: BoxDecoration(
            color: c.panel,
            border: Border(left: BorderSide(color: c.border)),
          ),
          child: Column(
            children: [
              _ToolDock(
                activeTool: ctrl.activeTool,
                cameraMode: st.cameraMode,
                isBottomDock: false,
                onCameraTap: () => ctrl.setCameraMode(!st.cameraMode),
                onToolTap: (tool) {
                  if (st.cameraMode) ctrl.setCameraMode(false);
                  ctrl.selectTool(tool, openMobileSheet: false);
                },
              ),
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
        ? 136.0
        : math.max(220.0, math.min(350.0, totalHeight * 0.42));

    return Column(
      children: [
        Expanded(
          child: _CanvasStageColumn(
            controller: ctrl,
            isDesktop: false,
          ),
        ),
        if (sheetOpen)
          Container(
            width: double.infinity,
            constraints: BoxConstraints(maxHeight: maxSheetHeight),
            decoration: BoxDecoration(
              color: c.panel,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              border: Border(
                top: BorderSide(color: c.borderStrong),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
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
        _ToolDock(
          activeTool: ctrl.activeTool,
          cameraMode: st.cameraMode,
          isBottomDock: true,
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
      ],
    );
  }
}

// =============================================================================
// TOP HEADER BAR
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
    return Container(
      height: isDesktop ? 56 : 50,
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 14 : 10),
      decoration: BoxDecoration(
        color: c.topBarBg,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          const AppIconBadge(
            iconName: 'top-bar-logo',
            size: 30,
            fallbackIcon: Icons.location_on_rounded,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              'GeoStamp Studio',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.text,
                fontSize: isDesktop ? 15 : 14,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
          ),
          const SizedBox(width: 8),
          _HeaderActionButton(
            iconName: 'upload',
            fallbackIcon: Icons.upload_file_rounded,
            label: isDesktop ? 'Upload Photo' : 'Upload',
            isPrimary: false,
            compact: !isDesktop,
            onTap: controller.pickImageFromFiles,
          ),
          const SizedBox(width: 8),
          _HeaderActionButton(
            iconName: 'export',
            fallbackIcon: Icons.download_rounded,
            label: isDesktop ? 'Export Image' : 'Export',
            isPrimary: true,
            compact: !isDesktop,
            onTap: () => showExportDialog(context, controller),
          ),
        ],
      ),
    );
  }
}

class _HeaderActionButton extends StatelessWidget {
  const _HeaderActionButton({
    required this.iconName,
    required this.fallbackIcon,
    required this.label,
    required this.isPrimary,
    required this.compact,
    required this.onTap,
  });

  final String iconName;
  final IconData fallbackIcon;
  final String label;
  final bool isPrimary;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Material(
      color: isPrimary ? c.accent : c.panel2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: BorderSide(
          color: isPrimary ? c.accent.withValues(alpha: 0.6) : c.borderStrong,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 6 : 7,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIconBadge(
                iconName: iconName,
                size: compact ? 15 : 17,
                fallbackIcon: fallbackIcon,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: isPrimary ? c.primaryButtonInk : c.text,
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
          center: const Alignment(0, -0.3),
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
                  const AppIconBadge(
                    iconName: 'exif-detected',
                    size: 17,
                    fallbackIcon: Icons.info_outline,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _exifBannerText(controller),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.text, fontSize: 11.5),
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
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const AppIconBadge(
                      iconName: 'sync-exif',
                      size: 13,
                      fallbackIcon: Icons.sync,
                    ),
                    label: const Text(
                      'Sync Map & Weather',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: controller.dismissExifBanner,
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: AppIconBadge(
                        iconName: 'close',
                        size: 14,
                        fallbackIcon: Icons.close,
                      ),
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
                    stagePadding: isDesktop ? 18.0 : 10.0,
                    onCropChanged: controller.updateCropRect,
                    onTapUpload: controller.pickImageFromFiles,
                    onFileDropped: (bytes, filename) =>
                        controller.loadImageBytes(bytes, filename),
                    onZoomChanged: controller.setViewportZoom,
                  ),
          ),
          Container(
            height: isDesktop ? 36 : 26,
            padding: EdgeInsets.symmetric(horizontal: isDesktop ? 14 : 10),
            decoration: BoxDecoration(
              color: c.panel,
              border: Border(top: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    '$name • $w × $h px',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.muted,
                      fontSize: isDesktop ? 11 : 10,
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
                    style: TextStyle(
                      color: c.muted,
                      fontSize: isDesktop ? 11 : 10,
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
// TOOL DOCK & MOBILE SHEET HEADER
// =============================================================================

class _ToolDock extends StatelessWidget {
  const _ToolDock({
    required this.activeTool,
    required this.cameraMode,
    required this.isBottomDock,
    this.hasActiveSheet = true,
    required this.onCameraTap,
    required this.onToolTap,
  });

  final InspectorTool activeTool;
  final bool cameraMode;
  final bool isBottomDock;
  final bool hasActiveSheet;
  final VoidCallback onCameraTap;
  final ValueChanged<InspectorTool> onToolTap;

  static const List<({InspectorTool tool, String label, String icon, IconData fallback})>
      _tabs = [
    (
      tool: InspectorTool.crop,
      label: 'Crop',
      icon: 'crop',
      fallback: Icons.crop_rotate,
    ),
    (
      tool: InspectorTool.map,
      label: 'Map',
      icon: 'map',
      fallback: Icons.map_outlined,
    ),
    (
      tool: InspectorTool.stamp,
      label: 'Stamp',
      icon: 'stamp',
      fallback: Icons.style_outlined,
    ),
    (
      tool: InspectorTool.env,
      label: 'Env',
      icon: 'env',
      fallback: Icons.thermostat_outlined,
    ),
    (
      tool: InspectorTool.exif,
      label: 'EXIF',
      icon: 'exif',
      fallback: Icons.camera_outlined,
    ),
    (
      tool: InspectorTool.settings,
      label: 'Settings',
      icon: 'settings',
      fallback: Icons.settings_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Container(
      height: isBottomDock ? 62 : 64,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: c.dockBg,
        border: Border(
          top: isBottomDock ? BorderSide(color: c.borderStrong) : BorderSide.none,
          bottom:
              isBottomDock ? BorderSide.none : BorderSide(color: c.border),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: _DockButton(
              iconName: 'camera',
              fallbackIcon: Icons.photo_camera_outlined,
              label: 'Camera',
              active: cameraMode,
              isCameraButton: true,
              onTap: onCameraTap,
            ),
          ),
          for (final t in _tabs)
            Expanded(
              child: _DockButton(
                iconName: t.icon,
                fallbackIcon: t.fallback,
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

class _DockButton extends StatelessWidget {
  const _DockButton({
    required this.iconName,
    required this.fallbackIcon,
    required this.label,
    required this.active,
    this.isCameraButton = false,
    required this.onTap,
  });

  final String iconName;
  final IconData fallbackIcon;
  final String label;
  final bool active;
  final bool isCameraButton;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final fg = active
        ? c.titleColor
        : isCameraButton
            ? c.accent
            : c.muted;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: active ? c.accentSoft : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: active ? c.accent : Colors.transparent,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIconBadge(
                iconName: iconName,
                size: 22,
                fallbackIcon: fallbackIcon,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: fg,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _sheetTitle(tool),
              style: TextStyle(
                color: c.titleColor,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Material(
            color: c.accent,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              onTap: onDone,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const AppIconBadge(
                      iconName: 'done',
                      size: 14,
                      fallbackIcon: Icons.check,
                    ),
                    const SizedBox(width: 5),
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
    );
  }

  String _sheetTitle(InspectorTool tool) {
    switch (tool) {
      case InspectorTool.crop:
        return 'Crop & Rotate';
      case InspectorTool.map:
        return 'Map & Place';
      case InspectorTool.stamp:
        return 'Stamp Style';
      case InspectorTool.env:
        return 'Weather & Sensors';
      case InspectorTool.exif:
        return 'EXIF Editor';
      case InspectorTool.settings:
        return 'Settings';
    }
  }
}
