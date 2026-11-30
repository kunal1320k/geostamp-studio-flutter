import 'package:material_ui/material_ui.dart';

import '../controllers/studio_controller.dart';
import '../models/geo_stamp_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_icon_badge.dart';
import '../widgets/interactive_geo_map.dart';

/// Renders the active inspector tab content for both the desktop 415px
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
            spacing: 6,
            runSpacing: 6,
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
          _GeoButton(
            iconName: 'rotate-left',
            fallbackIcon: Icons.rotate_left,
            label: 'Rotate -90°',
            compact: true,
            onTap: controller.rotateLeft,
          ),
          const SizedBox(width: 6),
          _GeoButton(
            iconName: 'rotate-right',
            fallbackIcon: Icons.rotate_right,
            label: 'Rotate +90°',
            compact: true,
            onTap: controller.rotateRight,
          ),
          const SizedBox(width: 6),
          _GeoButton(
            iconName: 'flip-horiz',
            fallbackIcon: Icons.flip,
            label: 'Flip H',
            compact: true,
            onTap: controller.flipHorizontal,
          ),
          const SizedBox(width: 6),
          _GeoButton(
            iconName: 'reset-defaults',
            fallbackIcon: Icons.restart_alt,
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
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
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
        _GeoCard(
          title: 'Crop & Orientation',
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              color: active ? c.titleColor : c.muted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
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
        _GeoCard(
          title: 'Search Place, Plus Code or GPS',
          trailing: _GeoButton(
            iconName: 'my-gps',
            fallbackIcon: Icons.my_location,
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
                    decoration: const InputDecoration(
                      hintText: 'Place, Plus Code, or "48.858, 2.294"',
                    ),
                    onChanged: ctrl.onSearchQueryChanged,
                    onSubmitted: (v) => ctrl.searchPlaces(v, directJump: true),
                  ),
                ),
                const SizedBox(width: 6),
                _GeoButton(
                  iconName: 'search',
                  fallbackIcon: Icons.search,
                  label: 'Search',
                  compact: true,
                  isSecondaryAccent: true,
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
              children: [
                Expanded(
                  child: _LabeledDropdown<MapLayerKind>(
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
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Stamp Map Zoom (${settings.mapZoom})',
                        style: TextStyle(
                          color: c.muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Slider(
                        min: 11,
                        max: 18,
                        divisions: 7,
                        value: settings.mapZoom.clamp(11, 18).toDouble(),
                        onChanged: (v) => ctrl.setMapZoom(v.round()),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        _GeoCard(
          title: 'Coordinates & Address',
          trailing: _GeoButton(
            iconName: 'auto-address',
            fallbackIcon: Icons.place_outlined,
            label: 'Auto-Address',
            compact: true,
            onTap: ctrl.reverseGeocodeCurrentLocation,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: _SyncedTextField(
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
                  child: _SyncedTextField(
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
            _SyncedTextField(
              label: 'Plus Code',
              value: tel.plusCode,
              onSubmittedOrChanged: (v) => ctrl.updateTelemetry(
                (t) => t.copyWith(plusCode: v),
              ),
            ),
            _SyncedTextField(
              label: 'Location Title',
              value: tel.addressLine1,
              onSubmittedOrChanged: (v) => ctrl.updateTelemetry(
                (t) => t.copyWith(addressLine1: v),
              ),
            ),
            _SyncedTextField(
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
    final c = context.geoColors;
    final stamp = controller.state.stamp;
    final parsedDt = DateTime.tryParse(stamp.dateTimeIso) ?? DateTime.now();
    final dtFormatted =
        '${parsedDt.year}-${_pad2(parsedDt.month)}-${_pad2(parsedDt.day)} '
        '${_pad2(parsedDt.hour)}:${_pad2(parsedDt.minute)}';

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        _GeoCard(
          title: 'Brand & Timestamp',
          trailing: _GeoButton(
            iconName: 'set-now',
            fallbackIcon: Icons.schedule,
            label: 'Sync Now',
            compact: true,
            onTap: controller.syncTimestampNow,
          ),
          children: [
            _SyncedTextField(
              label: 'Brand Title',
              value: stamp.brandTitle,
              onSubmittedOrChanged: (v) => controller.updateStamp(
                (s) => s.copyWith(brandTitle: v),
              ),
            ),
            _SyncedTextField(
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
            _SyncedTextField(
              label: 'Note Line',
              value: stamp.noteText,
              onSubmittedOrChanged: (v) => controller.updateStamp(
                (s) => s.copyWith(noteText: v),
              ),
            ),
            _SyncedTextField(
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
        _GeoCard(
          title: 'Stamp Style & Layout',
          children: [
            Row(
              children: [
                Expanded(
                  child: _LabeledDropdown<StampTemplate>(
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
                  child: _SyncedTextField(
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Size (${(stamp.sizeScale * 100).round()}%)',
                        style: TextStyle(color: c.muted, fontSize: 11),
                      ),
                      Slider(
                        min: 0.65,
                        max: 1.45,
                        value: stamp.sizeScale,
                        onChanged: (v) => controller.updateStamp(
                          (s) => s.copyWith(sizeScale: v),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Opacity (${(stamp.opacity * 100).round()}%)',
                        style: TextStyle(color: c.muted, fontSize: 11),
                      ),
                      Slider(
                        min: 0.25,
                        max: 0.98,
                        value: stamp.opacity,
                        onChanged: (v) => controller.updateStamp(
                          (s) => s.copyWith(opacity: v),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: _GeoButton(
                    iconName: 'choose-logo',
                    fallbackIcon: Icons.add_photo_alternate_outlined,
                    label: 'Choose Custom Logo',
                    onTap: controller.pickCustomLogo,
                  ),
                ),
                const SizedBox(width: 8),
                _GeoButton(
                  iconName: 'close',
                  fallbackIcon: Icons.close,
                  label: 'Reset',
                  isDanger: true,
                  onTap: controller.clearCustomLogo,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        _GeoCard(
          title: 'Stamp Elements (10 Toggles)',
          children: [
            _ToggleSwitchGrid(
              items: <_ToggleEntry>[
                _ToggleEntry(
                  label: 'Enable Stamp',
                  value: stamp.enabled,
                  onChanged: (v) =>
                      controller.updateStamp((s) => s.copyWith(enabled: v)),
                ),
                _ToggleEntry(
                  label: 'Map Thumbnail',
                  value: stamp.showMapThumb,
                  onChanged: (v) => controller
                      .updateStamp((s) => s.copyWith(showMapThumb: v)),
                ),
                _ToggleEntry(
                  label: 'Top Right Badge',
                  value: stamp.showTopBadge,
                  onChanged: (v) => controller
                      .updateStamp((s) => s.copyWith(showTopBadge: v)),
                ),
                _ToggleEntry(
                  label: 'App / Custom Icon',
                  value: stamp.showCustomIcon,
                  onChanged: (v) => controller
                      .updateStamp((s) => s.copyWith(showCustomIcon: v)),
                ),
                _ToggleEntry(
                  label: 'Plus Code',
                  value: stamp.showPlusCode,
                  onChanged: (v) => controller
                      .updateStamp((s) => s.copyWith(showPlusCode: v)),
                ),
                _ToggleEntry(
                  label: 'Note & Custom Field',
                  value: stamp.showNote,
                  onChanged: (v) =>
                      controller.updateStamp((s) => s.copyWith(showNote: v)),
                ),
                _ToggleEntry(
                  label: 'Temp & Compass',
                  value: stamp.showTempCompass,
                  onChanged: (v) => controller
                      .updateStamp((s) => s.copyWith(showTempCompass: v)),
                ),
                _ToggleEntry(
                  label: 'Weather & Sensors',
                  value: stamp.showEnvRow,
                  onChanged: (v) =>
                      controller.updateStamp((s) => s.copyWith(showEnvRow: v)),
                ),
                _ToggleEntry(
                  label: 'Show Altitude',
                  value: stamp.showAltitude,
                  onChanged: (v) => controller
                      .updateStamp((s) => s.copyWith(showAltitude: v)),
                ),
                _ToggleEntry(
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
        _GeoCard(
          title: 'Environmental Telemetry & Sensors',
          trailing: _GeoButton(
            iconName: 'fetch-weather',
            fallbackIcon: Icons.cloud_sync_outlined,
            label: controller.isFetchingEnv ? 'Syncing...' : 'Sync Telemetry',
            compact: true,
            isSecondaryAccent: true,
            onTap: controller.fetchEnvironmentalData,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: _SyncedTextField(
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
                  child: _SyncedTextField(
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
                  child: _SyncedTextField(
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
                  child: _SyncedTextField(
                    label: 'Temperature (°C)',
                    value: (tel.tempC ?? 22).toString(),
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
                  child: _LabeledDropdown<WeatherKind>(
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
                  child: _SyncedTextField(
                    label: 'Compass (°)',
                    value: tel.compassDeg.round().toString(),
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
                  child: _SyncedTextField(
                    label: 'Wind (km/h)',
                    value: (tel.windKmh ?? 0).toString(),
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
                  child: _SyncedTextField(
                    label: 'Humidity (%)',
                    value: (tel.humidityPct ?? 0).toString(),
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
                  child: _SyncedTextField(
                    label: 'Pressure (hPa)',
                    value: (tel.pressureHpa ?? 1013).toString(),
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
                  child: _SyncedTextField(
                    label: 'Magnetic (µT)',
                    value: tel.magUt.toStringAsFixed(1),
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
        _GeoCard(
          title: 'Camera & Metadata Tags',
          trailing: _GeoButton(
            iconName: 'clear-exif',
            fallbackIcon: Icons.delete_sweep_outlined,
            label: 'Clear',
            compact: true,
            isDanger: true,
            onTap: controller.clearExifFields,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: _SyncedTextField(
                    label: 'Camera Make',
                    value: exif.make,
                    onSubmittedOrChanged: (v) =>
                        controller.updateExif((e) => e.copyWith(make: v)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SyncedTextField(
                    label: 'Camera Model',
                    value: exif.model,
                    onSubmittedOrChanged: (v) =>
                        controller.updateExif((e) => e.copyWith(model: v)),
                  ),
                ),
              ],
            ),
            _SyncedTextField(
              label: 'Software',
              value: exif.software,
              onSubmittedOrChanged: (v) =>
                  controller.updateExif((e) => e.copyWith(software: v)),
            ),
            Row(
              children: [
                Expanded(
                  child: _SyncedTextField(
                    label: 'Exposure (e.g. 1/125)',
                    value: exif.exposure,
                    onSubmittedOrChanged: (v) =>
                        controller.updateExif((e) => e.copyWith(exposure: v)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SyncedTextField(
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
                  child: _SyncedTextField(
                    label: 'ISO Speed',
                    value: exif.iso,
                    keyboardType: TextInputType.number,
                    onSubmittedOrChanged: (v) =>
                        controller.updateExif((e) => e.copyWith(iso: v)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _SyncedTextField(
                    label: 'Focal Length (mm)',
                    value: exif.focalLength,
                    onSubmittedOrChanged: (v) => controller
                        .updateExif((e) => e.copyWith(focalLength: v)),
                  ),
                ),
              ],
            ),
            _SyncedTextField(
              label: 'UserComment (ASCII)',
              value: exif.userComment,
              hintText: 'Optional EXIF comment',
              onSubmittedOrChanged: (v) =>
                  controller.updateExif((e) => e.copyWith(userComment: v)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _GeoCard(
          title: 'Raw EXIF Dump Inspector',
          children: [
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 180),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.inputBg,
                borderRadius: BorderRadius.circular(8),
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
        _GeoCard(
          title: 'Appearance & Map Defaults',
          children: [
            _LabeledDropdown<AppThemeMode>(
              label: 'App Theme',
              value: settings.themeMode,
              items: const <DropdownMenuItem<AppThemeMode>>[
                DropdownMenuItem(
                  value: AppThemeMode.dark,
                  child: Text('Lavender Dark'),
                ),
                DropdownMenuItem(
                  value: AppThemeMode.light,
                  child: Text('Lavender Light'),
                ),
              ],
              onChanged: (v) {
                if (v != null) controller.setThemeMode(v);
              },
            ),
            _LabeledDropdown<MapLayerKind>(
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
        _GeoCard(
          title: 'Telemetry & Automation',
          children: [
            _SwitchTile(
              label: 'Auto Fetch Address',
              subtitle: 'Reverse-geocode when coordinates move',
              value: tel.autoFetchAddress,
              onChanged: (v) => controller.updateTelemetry(
                (t) => t.copyWith(autoFetchAddress: v),
              ),
            ),
            _SwitchTile(
              label: 'Auto Fetch Weather & Elevation',
              subtitle: 'Sync Open-Meteo telemetry on pin move',
              value: tel.autoFetchWeather,
              onChanged: (v) => controller.updateTelemetry(
                (t) => t.copyWith(autoFetchWeather: v),
              ),
            ),
            _SwitchTile(
              label: 'Mock Telemetry (Web Debug)',
              subtitle: 'Simulate live compass, µT & hPa stream on Web',
              value: settings.mockSensorsOnWeb,
              onChanged: controller.setMockSensorsOnWeb,
            ),
          ],
        ),
        const SizedBox(height: 12),
        _GeoCard(
          title: 'Presets (Local Storage)',
          children: [
            Row(
              children: [
                Expanded(
                  child: _GeoButton(
                    iconName: 'save-preset',
                    fallbackIcon: Icons.save_outlined,
                    label: 'Save Preset',
                    isSecondaryAccent: true,
                    onTap: controller.savePreset,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _GeoButton(
                    iconName: 'load-preset',
                    fallbackIcon: Icons.restore_page_outlined,
                    label: 'Load Preset',
                    onTap: () => controller.loadPreset(),
                  ),
                ),
              ],
            ),
            _GeoButton(
              iconName: 'reset-defaults',
              fallbackIcon: Icons.restart_alt,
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

// =============================================================================
// REUSABLE FORM & CARD PRIMITIVES
// =============================================================================

class _GeoCard extends StatelessWidget {
  const _GeoCard({
    required this.title,
    required this.children,
    this.trailing,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  style: TextStyle(
                    color: c.titleColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i != children.length - 1) const SizedBox(height: 9),
          ],
        ],
      ),
    );
  }
}

class _GeoButton extends StatelessWidget {
  const _GeoButton({
    required this.iconName,
    required this.fallbackIcon,
    required this.label,
    required this.onTap,
    this.compact = false,
    this.isSecondaryAccent = false,
    this.isDanger = false,
  });

  final String iconName;
  final IconData fallbackIcon;
  final String label;
  final VoidCallback onTap;
  final bool compact;
  final bool isSecondaryAccent;
  final bool isDanger;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final Color bg;
    final Color fg;
    final Color border;

    if (isDanger) {
      bg = c.danger.withValues(alpha: 0.14);
      fg = c.danger;
      border = c.danger.withValues(alpha: 0.38);
    } else if (isSecondaryAccent) {
      bg = c.accentStrong;
      fg = Colors.white;
      border = c.accent.withValues(alpha: 0.55);
    } else {
      bg = c.panel2;
      fg = c.text;
      border = c.borderStrong;
    }

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 9 : 12,
            vertical: compact ? 6 : 8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIconBadge(
                iconName: iconName,
                size: compact ? 15 : 17,
                fallbackIcon: fallbackIcon,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: compact ? 11 : 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SyncedTextField extends StatefulWidget {
  const _SyncedTextField({
    required this.label,
    required this.value,
    required this.onSubmittedOrChanged,
    this.hintText,
    this.maxLines = 1,
    this.keyboardType,
  });

  final String label;
  final String value;
  final ValueChanged<String> onSubmittedOrChanged;
  final String? hintText;
  final int maxLines;
  final TextInputType? keyboardType;

  @override
  State<_SyncedTextField> createState() => _SyncedTextFieldState();
}

class _SyncedTextFieldState extends State<_SyncedTextField> {
  late final TextEditingController _ctrl;
  late final FocusNode _focus;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.value);
    _focus = FocusNode();
  }

  @override
  void didUpdateWidget(covariant _SyncedTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && widget.value != _ctrl.text) {
      _ctrl.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: TextStyle(
            color: c.muted,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _ctrl,
          focusNode: _focus,
          maxLines: widget.maxLines,
          keyboardType: widget.keyboardType,
          style: TextStyle(color: c.text, fontSize: 12),
          decoration: InputDecoration(hintText: widget.hintText),
          onChanged: widget.onSubmittedOrChanged,
          onSubmitted: widget.onSubmittedOrChanged,
        ),
      ],
    );
  }
}

class _LabeledDropdown<T> extends StatelessWidget {
  const _LabeledDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: c.muted,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        DropdownButtonFormField<T>(
          initialValue: value,
          items: items,
          onChanged: onChanged,
          isExpanded: true,
          dropdownColor: c.panel,
          style: TextStyle(color: c.text, fontSize: 12),
          decoration: const InputDecoration(),
        ),
      ],
    );
  }
}

class _ToggleEntry {
  const _ToggleEntry({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
}

class _ToggleSwitchGrid extends StatelessWidget {
  const _ToggleSwitchGrid({required this.items});

  final List<_ToggleEntry> items;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      final left = items[i];
      final right = i + 1 < items.length ? items[i + 1] : null;
      rows.add(
        Row(
          children: [
            Expanded(child: _buildToggleTile(c, left)),
            const SizedBox(width: 6),
            Expanded(
              child: right != null
                  ? _buildToggleTile(c, right)
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
      if (i + 2 < items.length) {
        rows.add(const SizedBox(height: 6));
      }
    }
    return Column(children: rows);
  }

  Widget _buildToggleTile(GeoThemeColors c, _ToggleEntry entry) {
    return InkWell(
      onTap: () => entry.onChanged(!entry.value),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: c.inputBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: entry.value ? c.accent.withValues(alpha: 0.45) : c.border,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                entry.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: c.text,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Transform.scale(
              scale: 0.78,
              child: Switch.adaptive(
                value: entry.value,
                onChanged: entry.onChanged,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  const _SwitchTile({
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.geoColors;
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: c.inputBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: c.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: c.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: TextStyle(color: c.muted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
            Switch.adaptive(
              value: value,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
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
