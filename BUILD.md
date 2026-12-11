# Lightweight Baby – build notes

Flutter app (Android only). Tested with Flutter 3.50.3 stable / Dart 3.14.3.

## Build the release APK
1. Install Flutter 3.50.x stable and the Android SDK (cmdline-tools, platform-tools,
   the platform + build-tools that `flutter build` asks for; JDK 17+ is fine, 21 works).
2. `flutter pub get`
3. `flutter test`            (8 tests: logic, CSV round trip, screen renders)
4. `flutter build apk --release`
   → build/app/outputs/flutter-apk/app-release.apk

Signing: android/key.properties + android/keystore/lwb-release.jks (fixed release key).
KEEP THIS KEY: every future version must be signed with it, or Android refuses to
install the update over the old app (and the user would lose local data).

## Layout
- lib/models.dart       data classes
- lib/store.dart        single JSON file storage (app documents dir), all logic
- lib/csv_io.dart       versioned CSV export/import (format=1, merge by id)
- lib/notifications.dart daily weigh-in reminder
- lib/seed.dart         user's A/B/C program, preloaded
- lib/screens/*         UI
- assets/exercises.json + assets/ex/*.jpg  exercise library (Free Exercise DB, Unlicense)
- tools/                scripts that generated the library and the logo
- test/goldens/*.png    rendered screens (fonts in chips/buttons render as boxes in tests only)
