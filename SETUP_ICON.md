# Setting Up Your App Icon

## Step 1: Save Your Icon Image
1. Save your trash can icon image as `app_icon.png`
2. Place it in the `assets/images/` folder
3. Recommended size: **1024x1024 pixels** (square, PNG format)

## Step 2: Generate Icons
After placing the image file, run these commands in your terminal:

```bash
flutter pub get
flutter pub run flutter_launcher_icons
```

## Step 3: Rebuild Your App
For the icon to appear, you need to completely rebuild the app:

**For Android:**
```bash
flutter clean
flutter build apk
# Or for debug:
flutter run
```

**Important:** After rebuilding, you may need to:
- Uninstall the old app from your device
- Install the newly built app

The icon should now appear in your app launcher and when the app starts!

## Troubleshooting
- If the icon doesn't appear, try uninstalling the app completely and reinstalling
- Make sure the image file is exactly named `app_icon.png` and is in `assets/images/`
- The image should be square (same width and height)
- After running `flutter_launcher_icons`, check that files were generated in:
  - `android/app/src/main/res/mipmap-*/ic_launcher.png`
  - `ios/Runner/Assets.xcassets/AppIcon.appiconset/`

