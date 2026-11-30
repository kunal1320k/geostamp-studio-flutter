import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'controllers/studio_controller.dart';
import 'models/geo_stamp_state.dart';
import 'screens/studio_home_screen.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GeoStampStudioApp());
}

/// Root application widget for GeoStamp Studio with Lavender Dark and
/// Lavender Light multi-theme support.
class GeoStampStudioApp extends StatefulWidget {
  const GeoStampStudioApp({
    super.key,
    this.controller,
  });

  final StudioController? controller;

  @override
  State<GeoStampStudioApp> createState() => _GeoStampStudioAppState();
}

class _GeoStampStudioAppState extends State<GeoStampStudioApp> {
  late final StudioController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? StudioController();
    unawaited(_controller.initialize());
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final mode = _controller.state.settings.themeMode == AppThemeMode.light
            ? ThemeMode.light
            : ThemeMode.dark;

        return MaterialApp(
          title: 'GeoStamp Studio',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          home: StudioHomeScreen(controller: _controller),
        );
      },
    );
  }
}
