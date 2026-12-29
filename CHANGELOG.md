# Changelog

The Telegram bot posts the section of the released version to the testers
group when the GitHub Release has no notes of its own. Add a new section at
the top for every version, headed `## <version>`.

## 1.7.1
- Fixed: Google Play Protect blocked installing 1.7.0. The app no longer declares notification access, so the music bar has its buttons but no track name.

## 1.7.0
- **Music on the workout screen:** a slim bar with previous, play / pause and next. Works with YouTube Music, YouTube, Spotify and other players (Android). Can be turned off in Settings → Training.
- **System bar stays during a workout:** the workout screen no longer hides the status bar and the gesture bar, so switching apps takes one swipe.
- **Calories burned** now means the workout's active calories, the big number in Mi Fitness. A line under the numbers says where they come from, and the app's own heart-rate estimate is marked with ≈ everywhere and no longer includes resting calories.
- Calories the watch writes in long blocks are no longer cut off at the start and end of the workout.
- Fixed "From Mi Fitness via {1}".
- **My products** (Settings → Food AI): save the protein, yogurt etc. you eat often, with values found online by Claude or typed from the pack. Then just write "protein" in a meal. There is also a note for Claude that goes with every estimate.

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
