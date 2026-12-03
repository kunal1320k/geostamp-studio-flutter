import 'package:material_ui/material_ui.dart';

import '../controllers/studio_controller.dart';
import '../models/geo_stamp_state.dart';
import '../theme/app_theme.dart';
import '../theme/lucide_icons.dart';
import '../widgets/interactive_geo_map.dart';
import '../widgets/studio_ui.dart';

/// Renders the active inspector tab content for both the desktop 384px
/// sidebar and the mobile slide-up sheet.
class InspectorTabBody extends StatelessWidget {
  const InspectorTabBody({
    super.key,
    required this.controller,
    required this.tool,
    this.compactCrop = false,
  });

  final StudioController controller;
  final InspectorTool tool;
  final bool compactCrop;

  @override
  Widget build(BuildContext context) {
    switch (tool) {
      case InspectorTool.crop:
        return _CropTab(controller: controller, compact: compactCrop);
      case InspectorTool.map:
        return _MapTab(controller: controller);
      case InspectorTool.stamp:
        return _StampTab(controller: controller);
      case InspectorTool.env:
        return _EnvTab(controller: controller);
      case InspectorTool.exif:
        return _ExifTab(controller: controller);
      case InspectorTool.settings:
        return _SettingsTab(controller: controller);
    }
  }
}

// =============================================================================
// 1. CROP TAB
// =============================================================================

class _CropTab extends StatelessWidget {
  const _CropTab({
    required this.controller,
    required this.compact,
  });

  final StudioController controller;
  final bool compact;

  static const List<String> _aspectOptions = <String>[
    'Free',
    'Original',
    '1:1',
    '4:5',
    '3:4',
    '4:3',
    '16:9',
    '9:16',
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final transform = controller.state.transform;

    final pillsWidget = compact
        ? SizedBox(
            height: 32,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _aspectOptions.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, idx) {
                final label = _aspectOptions[idx];
                return _AspectPill(
                  label: label,
                  active: transform.aspectLabel.toLowerCase() ==
                      label.toLowerCase(),
                  onTap: () => controller.setAspectRatioLabel(label),
                );
              },
            ),
          )
        : Wrap(
            spacing: 7,
            runSpacing: 7,
            children: _aspectOptions
                .map(
                  (label) => _AspectPill(
                    label: label,
                    active: transform.aspectLabel.toLowerCase() ==
                        label.toLowerCase(),
                    onTap: () => controller.setAspectRatioLabel(label),
                  ),
                )
                .toList(),
          );

    final actionsRow = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          StudioButton(
            icon: LucideIcons.rotateCcw,
            label: 'Rotate -90°',
            compact: true,
            onTap: controller.rotateLeft,
          ),
          const SizedBox(width: 7),
          StudioButton(
            icon: LucideIcons.rotateCw,
            label: 'Rotate +90°',
            compact: true,
            onTap: controller.rotateRight,
          ),
          const SizedBox(width: 7),
          StudioButton(
            icon: LucideIcons.flipHorizontal2,
            label: 'Flip H',
            compact: true,
            active: transform.flipH,
            onTap: controller.flipHorizontal,
          ),
          const SizedBox(width: 7),
          StudioButton(
            icon: LucideIcons.eraser,
            label: 'Reset Crop',
            compact: true,
            isDanger: true,
            onTap: controller.resetCrop,
          ),
        ],
      ),
    );

    if (compact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            pillsWidget,
            const SizedBox(height: 8),
            actionsRow,
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        StudioCard(
          title: 'Crop & Orientation',
          icon: LucideIcons.crop,
          children: [
            Text(
              'Aspect Ratio',
              style: TextStyle(
                color: c.muted,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
            pillsWidget,
            const SizedBox(height: 2),
            actionsRow,
          ],
        ),
      ],
    );
  }
}

class _AspectPill extends StatelessWidget {
  const _AspectPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Material(
      color: active ? c.accentSoft : c.inputBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: active ? c.accent : c.borderStrong),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              color: active ? c.titleColor : c.muted,
              fontSize: 11.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// 2. MAP TAB
// =============================================================================

class _MapTab extends StatefulWidget {
  const _MapTab({required this.controller});

  final StudioController controller;

  @override
  State<_MapTab> createState() => _MapTabState();
}

class _MapTabState extends State<_MapTab> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final ctrl = widget.controller;
    final st = ctrl.state;
    final tel = st.telemetry;
    final settings = st.settings;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        StudioCard(
          title: 'Search Place, Plus Code or GPS',
          icon: LucideIcons.map,
          trailing: StudioButton(
            icon: LucideIcons.locateFixed,
            label: ctrl.isFetchingLocation ? 'Locating...' : 'My GPS',
            compact: true,
            onTap: ctrl.locateMe,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    style: TextStyle(color: c.text, fontSize: 12),
                    decoration: InputDecoration(
                      hintText: 'Place, Plus Code, or "48.858, 2.294"',
                      prefixIcon: Icon(
                        LucideIcons.search,
                        size: 15,
                        color: c.muted,
                      ),
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 34,
                      ),
                    ),
                    onChanged: ctrl.onSearchQueryChanged,
                    onSubmitted: (v) => ctrl.searchPlaces(v, directJump: true),
                  ),
                ),
                const SizedBox(width: 6),
                StudioButton(
                  icon: LucideIcons.search,
                  label: 'Search',
                  compact: true,
                  isPrimaryAccent: true,
                  onTap: () => ctrl.searchPlaces(
                    _searchCtrl.text,
                    directJump: true,
                  ),
                ),
              ],
            ),
            if (ctrl.isSearching)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (ctrl.searchResults.isNotEmpty)
              Container(
                constraints: const BoxConstraints(maxHeight: 190),
                decoration: BoxDecoration(
                  color: c.modalBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.borderStrong),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: ctrl.searchResults.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: c.border),
                  itemBuilder: (_, idx) {
                    final item = ctrl.searchResults[idx];
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        LucideIcons.mapPin,
                        size: 15,
                        color: c.accent,
                      ),
                      title: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.text,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: item.subtitle != null
                          ? Text(
                              item.subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: c.muted, fontSize: 11),
                            )
                          : null,
                      onTap: () {
                        _searchCtrl.text = item.label;
                        ctrl.selectSearchResult(item);
                      },
                    );
                  },
                ),
              ),
            InteractiveGeoMap(
              lat: tel.lat,
              lon: tel.lon,
              layer: settings.mapLayer,
              zoom: settings.mapZoom,
              height: 210,
              onLocationChanged: (lat, lon) => ctrl.updateLocation(lat, lon),
              onZoomChanged: ctrl.setMapZoom,
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: StudioDropdown<MapLayerKind>(
                    label: 'Map Layer',
                    value: settings.mapLayer,
                    items: MapLayerKind.values
                        .map(
                          (layer) => DropdownMenuItem<MapLayerKind>(
                            value: layer,
                            child: Text(_mapLayerLabel(layer)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) ctrl.setMapLayer(v);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StudioSliderRow(
                    label: 'Map Zoom',
                    valueText: '${settings.mapZoom}x',
                    icon: LucideIcons.zoomIn,
                    min: 11,
                    max: 18,
                    divisions: 7,
                    value: settings.mapZoom.clamp(11, 18).toDouble(),
                    onChanged: (v) => ctrl.setMapZoom(v.round()),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        StudioCard(
          title: 'Coordinates & Address',
          icon: LucideIcons.mapPin,
          trailing: StudioButton(
            icon: LucideIcons.navigation,
            label: 'Auto-Address',
            compact: true,
            onTap: ctrl.reverseGeocodeCurrentLocation,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: StudioTextField(
                    label: 'Latitude (°)',
                    value: tel.lat.toStringAsFixed(6),
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                      decimal: true,
                    ),
                    onSubmittedOrChanged: (v) {
                      final parsed = double.tryParse(v.trim());
                      if (parsed != null && parsed >= -90 && parsed <= 90) {
                        ctrl.updateLocation(
                          parsed,
                          tel.lon,
                          reverseGeo: false,
                          fetchWeather: false,
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StudioTextField(
                    label: 'Longitude (°)',
                    value: tel.lon.toStringAsFixed(6),
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                      decimal: true,
                    ),
                    onSubmittedOrChanged: (v) {
                      final parsed = double.tryParse(v.trim());
                      if (parsed != null && parsed >= -180 && parsed <= 180) {
                        ctrl.updateLocation(
                          tel.lat,
                          parsed,
                          reverseGeo: false,
                          fetchWeather: false,
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
            StudioTextField(
              label: 'Plus Code',
              value: tel.plusCode,
              onSubmittedOrChanged: (v) => ctrl.updateTelemetry(
                (t) => t.copyWith(plusCode: v),
              ),
            ),
            StudioTextField(
              label: 'Location Title',
              value: tel.addressLine1,
              onSubmittedOrChanged: (v) => ctrl.updateTelemetry(
                (t) => t.copyWith(addressLine1: v),
              ),
            ),
            StudioTextField(
              label: 'Full Address Line',
              value: tel.addressLine2,
              maxLines: 2,
              onSubmittedOrChanged: (v) => ctrl.updateTelemetry(
                (t) => t.copyWith(addressLine2: v),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// =============================================================================
// 3. STAMP TAB
// =============================================================================

class _StampTab extends StatelessWidget {
  const _StampTab({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final stamp = controller.state.stamp;
    final parsedDt = DateTime.tryParse(stamp.dateTimeIso) ?? DateTime.now();
    final dtFormatted =
        '${parsedDt.year}-${_pad2(parsedDt.month)}-${_pad2(parsedDt.day)} '
        '${_pad2(parsedDt.hour)}:${_pad2(parsedDt.minute)}';

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        StudioCard(
          title: 'Brand & Timestamp',
          icon: LucideIcons.stamp,
          trailing: StudioButton(
            icon: LucideIcons.clock,
            label: 'Sync Now',
            compact: true,
            onTap: controller.syncTimestampNow,
          ),
          children: [
            StudioTextField(
              label: 'Brand Title',
              value: stamp.brandTitle,
              onSubmittedOrChanged: (v) => controller.updateStamp(
                (s) => s.copyWith(brandTitle: v),
              ),
            ),
            StudioTextField(
              label: 'Timestamp (ISO or YYYY-MM-DD HH:mm)',
              value: dtFormatted,
              onSubmittedOrChanged: (v) {
                final normalized = v.trim().replaceFirst(' ', 'T');
                final dt = DateTime.tryParse(normalized);
                if (dt != null) {
                  controller.updateStamp(
                    (s) => s.copyWith(dateTimeIso: dt.toIso8601String()),
                  );
                }
              },
            ),
            StudioTextField(
              label: 'Note Line',
              value: stamp.noteText,
              onSubmittedOrChanged: (v) => controller.updateStamp(
                (s) => s.copyWith(noteText: v),
              ),
            ),
            StudioTextField(
              label: 'Custom Field (Optional)',
              value: stamp.customField,
              hintText: 'Optional site or tag',
              onSubmittedOrChanged: (v) => controller.updateStamp(
                (s) => s.copyWith(customField: v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        StudioCard(
          title: 'Stamp Style & Layout',
          icon: LucideIcons.slidersHorizontal,
          children: [
            Row(
              children: [
                Expanded(
                  child: StudioDropdown<StampTemplate>(
                    label: 'Template',
                    value: stamp.template,
                    items: const <DropdownMenuItem<StampTemplate>>[
                      DropdownMenuItem(
                        value: StampTemplate.classic,
                        child: Text('Classic'),
                      ),
                      DropdownMenuItem(
                        value: StampTemplate.minimal,
                        child: Text('Minimal'),
                      ),
                      DropdownMenuItem(
                        value: StampTemplate.field,
                        child: Text('Field'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        controller.updateStamp((s) => s.copyWith(template: v));
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StudioTextField(
                    label: 'Map Corner Label',
                    value: stamp.mapCornerLabel,
                    onSubmittedOrChanged: (v) => controller.updateStamp(
                      (s) => s.copyWith(mapCornerLabel: v),
                    ),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: StudioSliderRow(
                    label: 'Size',
                    valueText: '${(stamp.sizeScale * 100).round()}%',
                    min: 0.65,
                    max: 1.45,
                    value: stamp.sizeScale,
                    onChanged: (v) => controller.updateStamp(
                      (s) => s.copyWith(sizeScale: v),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StudioSliderRow(
                    label: 'Opacity',
                    valueText: '${(stamp.opacity * 100).round()}%',
                    min: 0.25,
                    max: 0.98,
                    value: stamp.opacity,
                    onChanged: (v) => controller.updateStamp(
                      (s) => s.copyWith(opacity: v),
                    ),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: StudioButton(
                    icon: LucideIcons.imagePlus,
                    label: 'Choose Custom Logo',
                    onTap: controller.pickCustomLogo,
                  ),
                ),
                const SizedBox(width: 8),
                StudioButton(
                  icon: LucideIcons.x,
                  label: 'Reset',
                  isDanger: true,
                  onTap: controller.clearCustomLogo,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        StudioCard(
          title: 'Stamp Elements (10 Toggles)',
          icon: LucideIcons.layers,
          children: [
            StudioToggleGrid(
              items: <StudioToggleEntry>[
                StudioToggleEntry(
                  icon: LucideIcons.eye,
                  label: 'Enable Stamp',
                  value: stamp.enabled,
                  onChanged: (v) =>
                      controller.updateStamp((s) => s.copyWith(enabled: v)),
                ),
                StudioToggleEntry(
                  icon: LucideIcons.map,
                  label: 'Map Thumbnail',
                  value: stamp.showMapThumb,
                  onChanged: (v) => controller
                      .updateStamp((s) => s.copyWith(showMapThumb: v)),
                ),
                StudioToggleEntry(
                  icon: LucideIcons.sparkles,
                  label: 'Top Right Badge',
                  value: stamp.showTopBadge,
                  onChanged: (v) => controller
                      .updateStamp((s) => s.copyWith(showTopBadge: v)),
                ),
                StudioToggleEntry(
                  icon: LucideIcons.image,
                  label: 'App / Custom Icon',
                  value: stamp.showCustomIcon,
                  onChanged: (v) => controller
                      .updateStamp((s) => s.copyWith(showCustomIcon: v)),
                ),
                StudioToggleEntry(
                  icon: LucideIcons.crosshair,
                  label: 'Plus Code',
                  value: stamp.showPlusCode,
                  onChanged: (v) => controller
                      .updateStamp((s) => s.copyWith(showPlusCode: v)),
                ),
                StudioToggleEntry(
                  icon: LucideIcons.info,
                  label: 'Note & Custom Field',
                  value: stamp.showNote,
                  onChanged: (v) =>
                      controller.updateStamp((s) => s.copyWith(showNote: v)),
                ),
                StudioToggleEntry(
                  icon: LucideIcons.thermometer,
                  label: 'Temp & Compass',
                  value: stamp.showTempCompass,
                  onChanged: (v) => controller
                      .updateStamp((s) => s.copyWith(showTempCompass: v)),
                ),
                StudioToggleEntry(
                  icon: LucideIcons.cloudSun,
                  label: 'Weather & Sensors',
                  value: stamp.showEnvRow,
                  onChanged: (v) =>
                      controller.updateStamp((s) => s.copyWith(showEnvRow: v)),
                ),
                StudioToggleEntry(
                  icon: LucideIcons.navigation,
                  label: 'Show Altitude',
                  value: stamp.showAltitude,
                  onChanged: (v) => controller
                      .updateStamp((s) => s.copyWith(showAltitude: v)),
                ),
                StudioToggleEntry(
                  icon: LucideIcons.mapPin,
                  label: 'Red Map Pin',
                  value: stamp.showRedPin,
                  onChanged: (v) =>
                      controller.updateStamp((s) => s.copyWith(showRedPin: v)),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

// =============================================================================
// 4. ENV TAB
// =============================================================================

class _EnvTab extends StatelessWidget {
  const _EnvTab({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final tel = controller.state.telemetry;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        StudioCard(
          title: 'Environmental Telemetry & Sensors',
          icon: LucideIcons.cloudSun,
          trailing: StudioButton(
            icon: LucideIcons.cloudDownload,
            label: controller.isFetchingEnv ? 'Syncing...' : 'Sync Telemetry',
            compact: true,
            isPrimaryAccent: true,
            onTap: controller.fetchEnvironmentalData,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: StudioTextField(
                    label: 'Latitude (°)',
                    value: tel.lat.toStringAsFixed(6),
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                      decimal: true,
                    ),
                    onSubmittedOrChanged: (v) {
                      final d = double.tryParse(v.trim());
                      if (d != null && d >= -90 && d <= 90) {
                        controller.updateLocation(
                          d,
                          tel.lon,
                          reverseGeo: false,
                          fetchWeather: false,
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StudioTextField(
                    label: 'Longitude (°)',
                    value: tel.lon.toStringAsFixed(6),
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                      decimal: true,
                    ),
                    onSubmittedOrChanged: (v) {
                      final d = double.tryParse(v.trim());
                      if (d != null && d >= -180 && d <= 180) {
                        controller.updateLocation(
                          tel.lat,
                          d,
                          reverseGeo: false,
                          fetchWeather: false,
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StudioTextField(
                    label: 'Altitude (m)',
                    value: tel.alt.round().toString(),
                    keyboardType: TextInputType.number,
                    onSubmittedOrChanged: (v) {
                      final d = double.tryParse(v.trim());
                      if (d != null) {
                        controller.updateTelemetry((t) => t.copyWith(alt: d));
                      }
                    },
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: StudioTextField(
                    label: 'Temperature (°C)',
                    value: (tel.tempC ?? 22).toString(),
                    prefixIcon: LucideIcons.thermometer,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                    ),
                    onSubmittedOrChanged: (v) {
                      final d = int.tryParse(v.trim());
                      if (d != null) {
                        controller
                            .updateTelemetry((t) => t.copyWith(tempC: d));
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StudioDropdown<WeatherKind>(
                    label: 'Weather',
                    value: tel.weather,
                    items: const <DropdownMenuItem<WeatherKind>>[
                      DropdownMenuItem(
                        value: WeatherKind.sun,
                        child: Text('Clear / Sun'),
                      ),
                      DropdownMenuItem(
                        value: WeatherKind.partly,
                        child: Text('Partly Cloudy'),
                      ),
                      DropdownMenuItem(
                        value: WeatherKind.cloud,
                        child: Text('Cloudy'),
                      ),
                      DropdownMenuItem(
                        value: WeatherKind.rain,
                        child: Text('Rain'),
                      ),
                      DropdownMenuItem(
                        value: WeatherKind.night,
                        child: Text('Clear Night'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        controller
                            .updateTelemetry((t) => t.copyWith(weather: v));
                      }
                    },
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: StudioTextField(
                    label: 'Compass (°)',
                    value: tel.compassDeg.round().toString(),
                    prefixIcon: LucideIcons.compass,
                    keyboardType: TextInputType.number,
                    onSubmittedOrChanged: (v) {
                      final d = double.tryParse(v.trim());
                      if (d != null) {
                        controller.updateTelemetry(
                          (t) => t.copyWith(
                            compassDeg: ((d % 360) + 360) % 360,
                          ),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StudioTextField(
                    label: 'Wind (km/h)',
                    value: (tel.windKmh ?? 0).toString(),
                    prefixIcon: LucideIcons.wind,
                    keyboardType: TextInputType.number,
                    onSubmittedOrChanged: (v) {
                      final d = int.tryParse(v.trim());
                      if (d != null) {
                        controller
                            .updateTelemetry((t) => t.copyWith(windKmh: d));
                      }
                    },
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: StudioTextField(
                    label: 'Humidity (%)',
                    value: (tel.humidityPct ?? 0).toString(),
                    prefixIcon: LucideIcons.droplets,
                    keyboardType: TextInputType.number,
                    onSubmittedOrChanged: (v) {
                      final d = int.tryParse(v.trim());
                      if (d != null) {
                        controller.updateTelemetry(
                          (t) => t.copyWith(humidityPct: d.clamp(0, 100)),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StudioTextField(
                    label: 'Pressure (hPa)',
                    value: (tel.pressureHpa ?? 1013).toString(),
                    prefixIcon: LucideIcons.gauge,
                    keyboardType: TextInputType.number,
                    onSubmittedOrChanged: (v) {
                      final d = int.tryParse(v.trim());
                      if (d != null) {
                        controller
                            .updateTelemetry((t) => t.copyWith(pressureHpa: d));
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StudioTextField(
                    label: 'Magnetic (µT)',
                    value: tel.magUt.toStringAsFixed(1),
                    prefixIcon: LucideIcons.magnet,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onSubmittedOrChanged: (v) {
                      final d = double.tryParse(v.trim());
                      if (d != null) {
                        controller
                            .updateTelemetry((t) => t.copyWith(magUt: d));
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

// =============================================================================
// 5. EXIF TAB
// =============================================================================

class _ExifTab extends StatelessWidget {
  const _ExifTab({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final exif = controller.state.exif;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        StudioCard(
          title: 'Camera & Metadata Tags',
          icon: LucideIcons.aperture,
          trailing: StudioButton(
            icon: LucideIcons.trash2,
            label: 'Clear',
            compact: true,
            isDanger: true,
            onTap: controller.clearExifFields,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: StudioTextField(
                    label: 'Camera Make',
                    value: exif.make,
                    onSubmittedOrChanged: (v) =>
                        controller.updateExif((e) => e.copyWith(make: v)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StudioTextField(
                    label: 'Camera Model',
                    value: exif.model,
                    onSubmittedOrChanged: (v) =>
                        controller.updateExif((e) => e.copyWith(model: v)),
                  ),
                ),
              ],
            ),
            StudioTextField(
              label: 'Software',
              value: exif.software,
              onSubmittedOrChanged: (v) =>
                  controller.updateExif((e) => e.copyWith(software: v)),
            ),
            Row(
              children: [
                Expanded(
                  child: StudioTextField(
                    label: 'Exposure (e.g. 1/125)',
                    value: exif.exposure,
                    onSubmittedOrChanged: (v) =>
                        controller.updateExif((e) => e.copyWith(exposure: v)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StudioTextField(
                    label: 'Aperture (f-number)',
                    value: exif.fNumber,
                    onSubmittedOrChanged: (v) =>
                        controller.updateExif((e) => e.copyWith(fNumber: v)),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: StudioTextField(
                    label: 'ISO Speed',
                    value: exif.iso,
                    keyboardType: TextInputType.number,
                    onSubmittedOrChanged: (v) =>
                        controller.updateExif((e) => e.copyWith(iso: v)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StudioTextField(
                    label: 'Focal Length (mm)',
                    value: exif.focalLength,
                    onSubmittedOrChanged: (v) => controller
                        .updateExif((e) => e.copyWith(focalLength: v)),
                  ),
                ),
              ],
            ),
            StudioTextField(
              label: 'UserComment (ASCII)',
              value: exif.userComment,
              hintText: 'Optional EXIF comment',
              onSubmittedOrChanged: (v) =>
                  controller.updateExif((e) => e.copyWith(userComment: v)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        StudioCard(
          title: 'Raw EXIF Dump Inspector',
          icon: LucideIcons.fileCode2,
          children: [
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 180),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.inputBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.border),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  exif.rawDump,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: c.titleColor,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// =============================================================================
// 6. SETTINGS TAB
// =============================================================================

class _SettingsTab extends StatelessWidget {
  const _SettingsTab({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final st = controller.state;
    final settings = st.settings;
    final tel = st.telemetry;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        StudioCard(
          title: 'Appearance & Map Defaults',
          icon: LucideIcons.settings2,
          children: [
            StudioDropdown<AppThemeMode>(
              label: 'App Theme',
              value: settings.themeMode,
              items: const <DropdownMenuItem<AppThemeMode>>[
                DropdownMenuItem(
                  value: AppThemeMode.dark,
                  child: Text('Obsidian Dark'),
                ),
                DropdownMenuItem(
                  value: AppThemeMode.light,
                  child: Text('Daylight Light'),
                ),
              ],
              onChanged: (v) {
                if (v != null) controller.setThemeMode(v);
              },
            ),
            StudioDropdown<MapLayerKind>(
              label: 'Default Map Layer',
              value: settings.mapLayer,
              items: MapLayerKind.values
                  .map(
                    (layer) => DropdownMenuItem<MapLayerKind>(
                      value: layer,
                      child: Text(_mapLayerLabel(layer)),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) controller.setMapLayer(v);
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        StudioCard(
          title: 'Telemetry & Automation',
          icon: LucideIcons.refreshCw,
          children: [
            StudioSwitchTile(
              icon: LucideIcons.mapPin,
              label: 'Auto Fetch Address',
              subtitle: 'Reverse-geocode when coordinates move',
              value: tel.autoFetchAddress,
              onChanged: (v) => controller.updateTelemetry(
                (t) => t.copyWith(autoFetchAddress: v),
              ),
            ),
            StudioSwitchTile(
              icon: LucideIcons.cloudSun,
              label: 'Auto Fetch Weather & Elevation',
              subtitle: 'Sync Open-Meteo telemetry on pin move',
              value: tel.autoFetchWeather,
              onChanged: (v) => controller.updateTelemetry(
                (t) => t.copyWith(autoFetchWeather: v),
              ),
            ),
            StudioSwitchTile(
              icon: LucideIcons.compass,
              label: 'Mock Telemetry (Web Debug)',
              subtitle: 'Simulate live compass, µT & hPa stream on Web',
              value: settings.mockSensorsOnWeb,
              onChanged: controller.setMockSensorsOnWeb,
            ),
          ],
        ),
        const SizedBox(height: 12),
        StudioCard(
          title: 'Presets (Local Storage)',
          icon: LucideIcons.bookmarkPlus,
          children: [
            Row(
              children: [
                Expanded(
                  child: StudioButton(
                    icon: LucideIcons.save,
                    label: 'Save Preset',
                    isPrimaryAccent: true,
                    onTap: controller.savePreset,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StudioButton(
                    icon: LucideIcons.folderOpen,
                    label: 'Load Preset',
                    onTap: () => controller.loadPreset(),
                  ),
                ),
              ],
            ),
            StudioButton(
              icon: LucideIcons.rotateCcw,
              label: 'Reset All Defaults',
              isDanger: true,
              onTap: controller.resetPresetAndDefaults,
            ),
            Text(
              'Uses free CORS-enabled Esri World Imagery, OpenStreetMap, Carto Dark, Nominatim, Photon & Open-Meteo.',
              style: TextStyle(color: c.muted, fontSize: 10.5, height: 1.35),
            ),
          ],
        ),
      ],
    );
  }
}

String _mapLayerLabel(MapLayerKind layer) {
  switch (layer) {
    case MapLayerKind.esriSat:
      return 'Satellite (Esri Imagery)';
    case MapLayerKind.osm:
      return 'Street (OpenStreetMap)';
    case MapLayerKind.cartoDark:
      return 'Dark Matter (Carto)';
    case MapLayerKind.googleSat:
      return 'Google Hybrid Satellite';
  }
}

String _pad2(int n) => n.toString().padLeft(2, '0');
