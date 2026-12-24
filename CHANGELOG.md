# Changelog

The Telegram bot posts the section of the released version to the testers
group when the GitHub Release has no notes of its own. Add a new section at
the top for every version, headed `## <version>`.

## 1.6.1
- **LIGHTWEIGHT!** is no longer a pop-up that dims the screen: the "Last time" block under the exercise name turns red and holds the suggestion with +2 / +2.5 / +5. Tap one to raise the weight, or just ignore it.

## 1.6.0
- After a workout there is one **Calories burned** field instead of Active / Total. It fills in from the watch by itself, keeps checking for a few minutes, has a ⟳ button to fetch again, and you can type the number yourself (your number is never overwritten).
- When the watch has not synced calories (Mi Fitness sometimes writes the workout without them), the app shows an estimate from heart rate marked with ≈ and replaces it once the real number arrives.
- Weight buttons are now −2.5 / −2 / +2 / +2.5.
- **LIGHTWEIGHT!** prompt: if last time you did 12+ reps of a barbell, dumbbell, machine or cable lift, the app offers +2 / +2.5 / +5 kg (not for abs, back extensions or bodyweight moves).

## 1.5.0
- Switching the language now refreshes every screen at once.
- Food: meal photos are estimated only when you tap **Estimate**, so no tokens are spent by accident.
- Body tab has a new torso icon.
- Health Connect: sleep, steps, body measurements, nutrition and more are read and saved as extra CSV files in the Google Drive backup.

## 1.4.0
- First-run welcome screen and one-time tips.
- Play Store readiness: privacy policy, store listing assets.
- User guide in English and Ukrainian (PDF).

## 1.3.1
- Ukrainian interface (Settings → Language).
- Fix: picking the Claude model did not refresh the card.

## 1.3.0
- New **Food** tab: take a photo of a meal and get a calorie and macro estimate from Claude (your own API key).
- Daily balance, goal and weight forecast.

## 1.2.0
- Workouts from your smartwatch are pulled in automatically through Health Connect (duration, calories, heart rate).

## 1.1.0
- Automatic backup to Google Drive (folder "Lightweight Baby").

## 1.0.1
- First release: workout plans, fullscreen workout mode with previous weights and reps, body weight log with reminder and chart, CSV export / import.
