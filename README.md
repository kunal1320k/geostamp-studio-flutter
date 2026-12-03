<p align="center">
  <img src="assets/icons/main-app-icon.png" alt="GeoStamp Studio App Icon" width="96" />
</p>

<h1 align="center">GeoStamp Studio v2.0.0</h1>

GeoStamp Studio is a cross-platform **Flutter** geolocation photo stamper, interactive map pin editor, live geo camera, and binary JPEG EXIF metadata editor.

- **Latest Release:** [https://github.com/kunal1320k/geostamp-studio-flutter/releases/latest](https://github.com/kunal1320k/geostamp-studio-flutter/releases/latest)

## What's New in v2.0.0

- **Obsidian Dark & Daylight Light Themes** with crisp Sky-Blue (`#38BDF8` / `#0284C7`) accents, frosted-glass floating mobile workspace, and a 3-pane desktop darkroom studio.
- **Lucide Vector Icons** (`assets/fonts/lucide.ttf`) across all tool rails, inspector tabs, camera HUD, export modal, and map controls, paired with a matching Sky-Blue app icon.
- **Google Maps-Style Red Locator Pin** (`InteractiveGeoMap`) and Sky-Blue rule-of-thirds crop overlay (`PhotoCropStage`).

## Build & Test

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
