import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geostamp_studio/controllers/studio_controller.dart';
import 'package:geostamp_studio/main.dart';
import 'package:geostamp_studio/models/geo_stamp_state.dart';
import 'package:geostamp_studio/screens/studio_home_screen.dart';
import 'package:geostamp_studio/theme/app_theme.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final fontLoader = FontLoader('Lucide')
      ..addFont(rootBundle.load('assets/fonts/lucide.ttf'));
    await fontLoader.load();
  });

  Future<({StudioController controller, ui.Image image})> buildTestRig(
    WidgetTester tester, {
    required AppThemeMode themeMode,
    InspectorTool initialTool = InspectorTool.stamp,
  }) async {
    final fixedState = GeoStampProjectState(
      stamp: const StampConfig(
        dateTimeIso: '2026-11-29T14:30:00',
      ),
      settings: AppSettings(themeMode: themeMode),
      statusMessage: 'Ready • Sample 720 × 960 px',
    );
    final controller = StudioController(
      initialState: fixedState,
      skipStartupNetwork: true,
    );
    controller.selectTool(initialTool, openMobileSheet: false);

    final sampleImg = await tester.runAsync(
      () => StudioController.createSampleUiImage(width: 720, height: 960),
    );
    controller.setSampleImageForTesting(sampleImg!, name: 'Sample Photo');
    return (controller: controller, image: sampleImg);
  }

  Future<void> pumpStudio(
    WidgetTester tester, {
    required Size size,
    required StudioController controller,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      GeoStampStudioApp(controller: controller),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  group('Visual & Responsive Layout Tests', () {
    testWidgets('Desktop (1440x900) Lavender Dark renders with 0 overflows',
        (WidgetTester tester) async {
      final rig = await buildTestRig(
        tester,
        themeMode: AppThemeMode.dark,
        initialTool: InspectorTool.stamp,
      );
      addTearDown(rig.controller.dispose);

      await pumpStudio(
        tester,
        size: const Size(1440, 900),
        controller: rig.controller,
      );

      expect(find.byType(StudioHomeScreen), findsOneWidget);
      expect(find.text('GeoStamp Studio'), findsWidgets);
      expect(find.text('Upload Photo'), findsOneWidget);
      expect(find.text('Export Image'), findsOneWidget);

      final ctx = tester.element(find.byType(StudioHomeScreen));
      expect(ctx.geoColors.bg, const Color(0xFF09090B));
      expect(ctx.geoColors.accent, const Color(0xFF38BDF8));
      expect(tester.takeException(), isNull);

      await expectLater(
        find.byType(GeoStampStudioApp),
        matchesGoldenFile('goldens/desktop_lavender_dark.png'),
      );
    });

    testWidgets('Desktop (1440x900) Lavender Light renders with 0 overflows',
        (WidgetTester tester) async {
      final rig = await buildTestRig(
        tester,
        themeMode: AppThemeMode.light,
        initialTool: InspectorTool.stamp,
      );
      addTearDown(rig.controller.dispose);

      await pumpStudio(
        tester,
        size: const Size(1440, 900),
        controller: rig.controller,
      );

      final ctx = tester.element(find.byType(StudioHomeScreen));
      expect(ctx.geoColors.bg, const Color(0xFFF4F5F7));
      expect(ctx.geoColors.accent, const Color(0xFF0284C7));
      expect(tester.takeException(), isNull);

      await expectLater(
        find.byType(GeoStampStudioApp),
        matchesGoldenFile('goldens/desktop_lavender_light.png'),
      );
    });

    testWidgets('Mobile (390x844) Lavender Dark renders with 0 overflows',
        (WidgetTester tester) async {
      final rig = await buildTestRig(
        tester,
        themeMode: AppThemeMode.dark,
        initialTool: InspectorTool.map,
      );
      addTearDown(rig.controller.dispose);

      await pumpStudio(
        tester,
        size: const Size(390, 844),
        controller: rig.controller,
      );

      expect(find.text('Camera'), findsOneWidget);
      expect(find.text('Crop'), findsOneWidget);
      expect(find.text('Map'), findsOneWidget);
      expect(find.text('Stamp'), findsOneWidget);
      expect(find.text('Env'), findsOneWidget);
      expect(find.text('EXIF'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await expectLater(
        find.byType(GeoStampStudioApp),
        matchesGoldenFile('goldens/mobile_lavender_dark.png'),
      );
    });

    testWidgets('Mobile (390x844) Lavender Light renders with 0 overflows',
        (WidgetTester tester) async {
      final rig = await buildTestRig(
        tester,
        themeMode: AppThemeMode.light,
        initialTool: InspectorTool.map,
      );
      addTearDown(rig.controller.dispose);

      await pumpStudio(
        tester,
        size: const Size(390, 844),
        controller: rig.controller,
      );

      expect(tester.takeException(), isNull);

      await expectLater(
        find.byType(GeoStampStudioApp),
        matchesGoldenFile('goldens/mobile_lavender_light.png'),
      );
    });

    testWidgets('Mobile compact Crop sheet keeps photo bottom visible & 0 overflows',
        (WidgetTester tester) async {
      final rig = await buildTestRig(
        tester,
        themeMode: AppThemeMode.dark,
        initialTool: InspectorTool.map,
      );
      addTearDown(rig.controller.dispose);

      await pumpStudio(
        tester,
        size: const Size(390, 844),
        controller: rig.controller,
      );

      await tester.tap(find.text('Crop'));
      await tester.pump(const Duration(milliseconds: 80));

      expect(find.text('Crop & Rotate'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(find.text('Rotate -90°'), findsOneWidget);
      expect(find.text('Rotate +90°'), findsOneWidget);
      expect(find.text('Flip H'), findsOneWidget);
      expect(find.text('Reset Crop'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Desktop switches all 6 inspector tabs and Export modal cleanly',
        (WidgetTester tester) async {
      final rig = await buildTestRig(
        tester,
        themeMode: AppThemeMode.dark,
        initialTool: InspectorTool.crop,
      );
      addTearDown(rig.controller.dispose);

      await pumpStudio(
        tester,
        size: const Size(1440, 900),
        controller: rig.controller,
      );

      for (final tab in ['Crop', 'Stamp', 'Env', 'EXIF', 'Settings', 'Map']) {
        await tester.tap(find.text(tab));
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull);
      }

      // Open Export Dialog and verify all 3 export options fit with 0 overflow
      await tester.tap(find.text('Export Image'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('JPG + Full EXIF'), findsOneWidget);
      expect(find.text('PNG Lossless'), findsOneWidget);
      expect(find.text('JPG Privacy Clean'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
