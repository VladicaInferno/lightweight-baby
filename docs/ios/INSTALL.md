# Install Lightweight Baby on iPhone (AltStore)

The app is not in the App Store. You install it yourself with **AltStore** and your own free Apple ID. It takes about 15 minutes the first time and needs a computer once.

**Source for updates:** `https://github.com/VladicaInferno/lightweight-baby/releases/latest/download/altstore-source.json`
**The .ipa file:** [latest release](https://github.com/VladicaInferno/lightweight-baby/releases/latest)

## 1. Install AltStore (once, with a computer)
1. On a Windows PC or Mac, download **AltServer** from [altstore.io](https://altstore.io) and install it. Windows also needs iTunes and iCloud from apple.com (not from the Microsoft Store).
2. Connect the iPhone with a cable, unlock it and tap **Trust**.
3. Click the AltServer icon (Windows tray / Mac menu bar) → **Install AltStore** → pick your iPhone → sign in with your Apple ID. A spare Apple ID is fine.
4. On the iPhone: **Settings → General → VPN & Device Management** → tap your Apple ID → **Trust**.
5. iOS 16 and newer: **Settings → Privacy & Security → Developer Mode** → on, restart, confirm.

## 2. Install Lightweight Baby
Either way works:
- **With updates (recommended):** AltStore → **Sources** → **+** → paste the source address above → open Lightweight Baby → **Free** / **Install**.
- **From the file:** download the `.ipa` from the release in Safari → AltStore → **My Apps** → **+** → pick the file.

## 3. Keep it working (every 7 days)
A free Apple ID signs apps for 7 days only. AltStore refreshes them automatically when the iPhone and the computer with AltServer are on the same Wi-Fi (keep AltServer running). You can also open AltStore → **My Apps** → **Refresh All**. If an app expires, your data stays: refresh it and it opens again.

## Good to know
- A free Apple ID allows 3 sideloaded apps at once (AltStore counts as one).
- **Apple Health** may be unavailable in sideloaded builds. Then enter workout duration and calories by hand on the finish screen.
- **Google Drive backup** works only if the build has a Google client set up. Otherwise use Settings → Data → Export to file (CSV); the file can go to Files / iCloud Drive.
- **Food photos** need your own Claude API key (Settings → Food). The key stays on the phone.
- No computer for refreshes? **SideStore** ([sidestore.io](https://sidestore.io)) refreshes on the phone itself, but its setup is more technical.
