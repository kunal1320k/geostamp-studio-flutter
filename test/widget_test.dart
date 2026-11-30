import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:geostamp_studio/controllers/studio_controller.dart';
import 'package:geostamp_studio/main.dart';
import 'package:geostamp_studio/models/geo_stamp_state.dart';

void main() {
  testWidgets('GeoStampStudioApp boots cleanly without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = StudioController(skipStartupNetwork: true);
    addTearDown(controller.dispose);

    final sampleImg = await tester.runAsync(
      () => StudioController.createSampleUiImage(width: 360, height: 480),
    );
    controller.setSampleImageForTesting(sampleImg!);

    await tester.pumpWidget(GeoStampStudioApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('GeoStamp Studio'), findsOneWidget);
    expect(find.text('Upload Photo'), findsOneWidget);
    expect(find.text('Export Image'), findsOneWidget);
    expect(controller.state.settings.themeMode, AppThemeMode.dark);
    expect(tester.takeException(), isNull);
  });
}
