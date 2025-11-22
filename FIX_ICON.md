# Fixing App Icon Not Showing

The icon files have been generated, but you need to do a complete rebuild for the icon to appear.

## Steps to Fix:

### 1. Make sure your icon image exists
- Check that `assets/images/app_icon.png` exists
- If not, save your trash can icon image there first

### 2. Generate icons (if not done already)
```bash
flutter pub get
flutter pub run flutter_launcher_icons
```

### 3. Clean and rebuild the app
```bash
flutter clean
flutter pub get
```

### 4. For Android - Uninstall and Reinstall
**Important:** Android caches app icons, so you MUST:

1. **Uninstall the app completely** from your device:
   - Go to Settings > Apps > image_cleaner > Uninstall
   - OR use: `adb uninstall com.example.image_cleaner`

2. **Rebuild and install:**
   ```bash
   flutter run
   ```
   OR build an APK:
   ```bash
   flutter build apk
   adb install build\app\outputs\flutter-apk\app-debug.apk
   ```

### 5. Clear Android Launcher Cache (if still not showing)
Sometimes Android launchers cache icons. Try:
- Restart your phone
- Clear launcher cache: Settings > Apps > [Your Launcher] > Storage > Clear Cache
- Or use a different launcher temporarily to test

### 6. Verify Icon Files
Check that these files were updated:
- `android/app/src/main/res/mipmap-*/ic_launcher.png` (all sizes)
- `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml` (adaptive icon)

If adaptive icon files don't exist, the icon generation may have failed. Check the output of `flutter pub run flutter_launcher_icons` for errors.

