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

## Google Drive backup (v1.1+)
Needs a Google Cloud project with the Drive API enabled and an OAuth client of type
Android: package `com.lightweightbaby.app`, SHA-1 of the release cert
`8E:41:03:53:8F:CB:16:30:EC:F2:AB:EA:8F:C4:4A:E7:86:2A:F2:78`. No client id or secret
lives in the code (Android authorizes by package + certificate). Publish the consent
screen ("In production"), otherwise Google expires the grant every 7 days.

The keystore and android/key.properties are git-ignored; they are kept outside the repo.

## Health Connect (v1.2+)
Read-only Health Connect access via the `health` package (minSdk 26, MainActivity is a
FlutterFragmentActivity). lib/health/health_sync.dart reads exercise sessions plus active /
total calories and heart rate in each session's time (records of the same app as the session),
lib/health/watch_match.dart links them to app workouts by time overlap (>= 10 min or 30 % of the
shorter one). Linked workouts are refreshed on later syncs (only empty fields are filled, so hand
edits stay). Unlinked watch workouts can be imported (fromWatch = true, no sets) or linked by
hand in Settings → Smartwatch → Watch workouts. Sync runs on start, on resume (> 2 min since the
last one), every 5 min while a recent workout is not complete, and 30 s after saving a workout.

## Food tab (v1.3+)
lib/food/: meal.dart (Meal, FoodItem, DayEnergy), nutrition.dart (Mifflin-St Jeor BMR, daily
balance, target, forecast), food_ai.dart (Claude Messages API over plain HTTP: the user's own
API key in flutter_secure_storage, never in the JSON/CSV/Drive; models claude-haiku-5-5 (default)
or claude-sonnet-5-5; structured output via output_config.format json_schema, effort low; falls
back to "JSON only" prompt if the API rejects the format). Photos: image_picker, resized to
1568 px, stored in <documents>/food_photos/<meal id>.jpg. Burned kcal: BMR + Health Connect
active calories (one source app per day), else BMR × activity factor. Drive: food.csv,
daily_nutrition.csv, profile.csv and food/YYYY-MM-DD_HH-MM_<meal>.jpg (each photo uploaded once,
renamed if the meal time changes). Health Connect additionally reads STEPS and
BASAL_METABOLIC_RATE.

## Workout calories (v1.7)
Session.calories = active kcal (WatchWorkout.kcal: active first, total only when there is no active).
Mi Fitness writes only active calories to Health Connect, no total per workout. workoutKcal() in
watch_match.dart sums the records and handles blocks that cross the workout's bounds. The raw records
go to Drive as watch_kcal_records.csv, to compare with the watch. The heart-rate estimate (Keytel) has
resting energy (Mifflin-St Jeor) taken off.

## Music bar (v1.7, Android)
lib/media/ + MediaControl.kt, channel lwb/media, polled once a second while the workout screen is
open. Without notification access: media key events and AudioManager.isMusicActive. With it:
MediaSessionManager.getActiveSessions through NowPlayingListener (all notification types filtered out
in the manifest). Sideloaded installs need App info → ⋮ → Allow restricted settings first.

## My products (v1.7)
lib/food/my_food.dart, screens/my_foods.dart. foodContext() puts products and settings.foodNote in
front of each estimate. FoodAI.lookupProduct() uses the web_search server tool (max 3 searches, handles
pause_turn). CSV record `my_food`.
