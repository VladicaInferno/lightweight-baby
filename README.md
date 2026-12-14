# Lightweight Baby

Offline strength-training tracker for Android (Flutter). OLED black + red.

- Workout plans with rotating days A/B/C…, fullscreen workout mode, one working set per exercise
  with the previous result shown and +2 / +2.5 / +5 kg buttons.
- Body weight log with daily reminder and averaged chart.
- CSV export/import (versioned, merge by id).
- Optional Google Drive auto-backup (v1.1): folder "Lightweight Baby" with the full backup plus flat
  `workouts.csv`, `sessions.csv`, `body_weight.csv` and a `README.md` for analysis by an AI agent.
  Uses only the `drive.file` scope. Code: `lib/cloud/`.

Build: see [BUILD.md](BUILD.md). The release keystore is NOT in this repo (see BUILD.md).

Testers' Telegram group and release bot: [docs/telegram/SETUP.md](docs/telegram/SETUP.md).
Release notes live in [CHANGELOG.md](CHANGELOG.md).
