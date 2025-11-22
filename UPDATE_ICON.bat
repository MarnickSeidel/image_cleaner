@echo off
echo Generating app icons...
flutter pub run flutter_launcher_icons

echo.
echo Cleaning build cache...
flutter clean

echo.
echo Getting dependencies...
flutter pub get

echo.
echo ========================================
echo Icon generation complete!
echo.
echo IMPORTANT: You must now:
echo 1. Uninstall the app from your device
echo 2. Run: flutter run
echo.
echo The icon should appear after reinstalling!
echo ========================================
pause

