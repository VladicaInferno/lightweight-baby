# Sharing with friends and publishing

## What already works for anyone
- No accounts, no server: all data lives on the friend's phone.
- Google Drive backup signs in with the friend's own Google account and writes only
  to their own Drive (`drive.file` scope).
- Health Connect reads the friend's own watch data.
- Food photo AI uses the friend's own Anthropic API key (Settings → Food AI). No key
  is built into the app. Without a key everything else works.
- First start: welcome flow (language, how it works, sample plan / own plan / restore
  backup, optional extras) and one-time tips on each tab. The sample plan has no
  weights, so a friend starts from their own numbers.

## Owner to-do: Google Cloud (Drive backup for friends)
While the OAuth consent screen is in **Testing**, only listed test users (max 100) can
connect Drive. Either add each friend's Gmail under Audience → Test users, or publish
the app ("In production"). `drive.file` is a non-sensitive scope: production needs
only brand verification (app name, logo, homepage + privacy policy on a verified
domain), no security assessment.

## Google Play
1. Developer account ($25 once, identity verification).
2. New personal accounts must run a **closed test with at least 12 testers for 14
   days** before production. Friends can be those testers (Play Store link, no APK).
3. Upload `LightweightBaby-vX.aab` (signed with the release key; enrol in Play App
   Signing and keep `lwb-release.jks` as the upload key).
4. If you also want the Drive backup to work for Play installs, add a second Android
   OAuth client in Google Cloud with the **Play App Signing** SHA-1 from Play Console
   → Test and release → App integrity.
5. App content forms:
   - Privacy policy URL: https://vladicainferno.github.io/lightweight-baby/privacy.html
   - **Health apps declaration** (Health Connect): reads exercise, heart rate, active +
     total calories, steps, basal metabolic rate; purpose: fitness tracking, energy
     balance; read only; history permission used to match older watch workouts.
   - Data safety: no data collected by the developer. Data shared: meal photos/text
     sent to Anthropic only when the user requests an estimate (user's own key),
     encrypted in transit, not used for ads. Data can be deleted by uninstalling.
     Google Drive backup goes to the user's own account.
   - Ads: none. Target audience: 18+ (fitness / nutrition). Content rating: questionnaire.
   - Category: Health & Fitness.
6. Target API: currently 36 (Android 16), which meets the Aug 2026 requirement.

## iOS (when an Apple Developer account exists)
- Health Connect → Apple HealthKit (entitlement + usage strings).
- Google Sign-In needs an iOS OAuth client (bundle id) in Google Cloud.
- Notifications need iOS permission prompt; file picker/share work as is.
- Distribution: TestFlight (up to 10,000 testers by email/link) or App Store.
