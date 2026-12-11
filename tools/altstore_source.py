"""Prints an AltStore / SideStore source (apps.json) for one release.

Usage: altstore_source.py VERSION IPA_URL IPA_SIZE ICON_URL
The CI attaches the output to the GitHub Release as altstore-source.json; the
stable address .../releases/latest/download/altstore-source.json always points
to the newest one, so friends who added it as a source get updates.
"""
import datetime
import json
import sys

version, url, size, icon = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
today = datetime.date.today().isoformat()
desc = (
    "Minimalist strength training tracker: workout plans, previous weights "
    "and reps, body weight chart, food photos with calorie estimates. "
    "Data stays on the phone."
)
src = {
    "name": "Lightweight Baby",
    "identifier": "com.lightweightbaby.source",
    "subtitle": "Strength training tracker",
    "iconURL": icon,
    "tintColor": "#E10600",
    "apps": [
        {
            "name": "Lightweight Baby",
            "bundleIdentifier": "com.lightweightbaby.app",
            "developerName": "Lightweight Baby",
            "subtitle": "Strength training tracker",
            "localizedDescription": desc,
            "iconURL": icon,
            "tintColor": "#E10600",
            "category": "lifestyle",
            "versions": [
                {
                    "version": version,
                    "date": today,
                    "size": size,
                    "downloadURL": url,
                    "minOSVersion": "15.0",
                }
            ],
            # legacy single-version fields for older AltStore builds
            "version": version,
            "versionDate": today,
            "downloadURL": url,
            "size": size,
            "appPermissions": {
                "entitlements": ["com.apple.developer.healthkit"],
                "privacy": {
                    "NSCameraUsageDescription": "Meal photos for calorie estimates.",
                    "NSPhotoLibraryUsageDescription": "Pick a meal photo.",
                    "NSHealthShareUsageDescription": "Read watch workouts, heart rate, calories and steps.",
                },
            },
        }
    ],
    "news": [],
}
print(json.dumps(src, indent=2, ensure_ascii=False))
