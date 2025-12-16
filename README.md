# Image Cleaner

A beautiful Flutter app to help you organize and clean up your photos and videos efficiently. Swipe through your media and reclaim storage space with ease.

## Features

### 📸 Media Management
- **Browse Albums**: View all your photo and video albums organized by category
- **Filter by Type**: Filter your media by:
  - **All**: See all media together
  - **Images**: Photos and screenshots
  - **Videos**: All video files including camera recordings
  - **Screenshots**: Screenshot images
  - **Files**: Other file types
- **Search Albums**: Quickly find albums using the search bar

### 🎯 Swipe to Clean
- **Swipe Gestures**: 
  - Swipe left or right to mark photos for deletion
  - Swipe the opposite direction to keep photos
  - Customizable swipe direction in settings
- **Visual Feedback**: Badges appear showing "TRASH" or "KEEP" as you swipe
- **Smooth Animations**: Fluid swipe animations with rotation effects

### ⚙️ Cleanup Modes

#### Manual Review Mode
- Swipe photos to add them to a pending deletions list
- Review all pending deletions before final confirmation
- Undo deletions if you change your mind

#### Auto-Deletion Mode
- Set a timer (10 seconds to 2 minutes)
- Photos are automatically deleted after the timer expires
- Perfect for quick cleanup sessions

#### Customizable Settings
- Choose your preferred cleanup style (manual or auto)
- Adjust auto-deletion delay with a slider
- Customize swipe direction (left or right to delete)

### 📊 Statistics & Tracking
- **Total Saved Space**: Track how much storage you've reclaimed (in MB)
- **Files Deleted**: Count of files you've removed
- **Total Wins**: Click to view detailed statistics
- **Statistics Screen**: Comprehensive overview including:
  - Total saved MB
  - Amount of files deleted
  - Average file size
  - Current mode
  - Efficiency metrics

### 🎬 Video Support
- **Video Playback**: Tap any video thumbnail to play it in full screen
- **Video Thumbnails**: High-quality thumbnails for all videos
- **Video Indicators**: Visual play button overlay on video thumbnails
- **Video Album Browsing**: Browse and manage videos just like photos

### 🖼️ Photo Information
- **Resolution**: See photo resolution (e.g., "1920×1080")
- **Captured Time**: View when the photo was taken
- **Storage Saved**: Real-time tracking of MB reclaimed per photo

### 🎨 Beautiful UI
- **Liquid Glass Design**: Modern, translucent UI elements with backdrop blur
- **Floating Overlays**: Photo info and action buttons float elegantly over images
- **Smooth Animations**: Polished transitions and animations throughout
- **Intuitive Layout**: Easy-to-use interface with clear visual hierarchy

### 📱 Pending Deletions
- **Review Before Delete**: All swiped photos go to a pending list first
- **Batch Operations**: 
  - Apply manual deletions all at once
  - Delete timed items immediately
  - Undo any pending deletion
- **Deletion Status**: Clear indicators showing manual vs auto-deletion items

### 🔍 Album Features
- **Album Thumbnails**: See preview thumbnails for each album
- **Accurate Counts**: 
  - Smart counting that shows correct item counts per filter
  - Videos section shows only video counts
  - Screenshots section shows only screenshot counts
- **Quick Access**: Tap any album to start cleaning

## Getting Started

### Prerequisites
- Flutter SDK (latest stable version)
- Android Studio / Xcode for development
- Android device running Android 13+ (for granular media permissions) or iOS device

### Installation

1. Clone the repository:
```bash
git clone <repository-url>
cd image_cleaner
```

2. Install dependencies:
```bash
flutter pub get
```

3. Run the app:
```bash
flutter run
```

### Permissions
The app requires the following permissions:
- **READ_MEDIA_IMAGES**: To access your photos
- **READ_MEDIA_VIDEO**: To access your videos
- **READ_EXTERNAL_STORAGE** (Android 12 and below): For older Android versions

These permissions are automatically requested when you first open the app.

## Usage

### Basic Workflow

1. **Select a Filter**: Choose between All, Images, Videos, Screenshots, or Files at the top of the home screen
2. **Pick an Album**: Tap on any album from the list
3. **Swipe Through Media**: 
   - Swipe in the delete direction to mark for deletion
   - Swipe in the keep direction to skip
4. **Review Deletions**: Check the pending deletions screen
5. **Confirm**: Apply deletions when ready

### Tips for Best Results

- **Start with Screenshots**: Screenshots are often the easiest to clean up
- **Use Auto-Mode for Quick Sessions**: Set a short timer for fast cleanup
- **Use Manual Mode for Important Photos**: Review carefully before deleting
- **Check Statistics**: Track your progress in the statistics screen
- **Video Playback**: Tap videos to play them and verify before deletion

## Settings

Access settings from the home screen by tapping the settings icon:

- **Cleanup Style**: Switch between manual review and auto-deletion
- **Auto-Deletion Timer**: Adjust delay between 10 seconds and 2 minutes
- **Swipe Direction**: Customize which direction triggers deletion

## Technical Details

### Architecture
- **State Management**: Provider pattern for preferences
- **Photo Management**: `photo_manager` package for media access
- **Video Playback**: `video_player` package for video functionality
- **Persistence**: `shared_preferences` for saving user settings

### Platform Support
- ✅ Android (API 21+)
- ✅ iOS (supported)
- Material Design with custom theming

## Safety Features

- **Pending Deletions**: Nothing is deleted immediately
- **Undo Functionality**: Change your mind? Undo any pending deletion
- **Review Screen**: Always review before final deletion
- **Separate Timers**: Manual and auto-deletions are handled separately

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## License

[Add your license here]

## Support

For issues, questions, or suggestions, please open an issue on the repository.

---

**Note**: This app helps you manage your media library. Always review items carefully before deleting, as deleted files cannot be recovered through the app.
