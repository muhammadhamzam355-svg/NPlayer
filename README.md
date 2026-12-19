# NPlayer

NPlayer is an Android-first Flutter media browser and offline media organizer.

## Current implementation
- Four primary destinations: Browser, Downloads, Library and Settings.
- WebView browser with HTTP/HTTPS navigation, search, back/forward, reload and loading/error states.
- Persistent dark/light theme preference and a dedicated settings screen with saved browser/download preferences and clear-history action.
- Persistent direct-file download queue with sequential task execution, progress, pause, resume, cancel and removal controls.
- Range-based resume when the origin server supports HTTP byte ranges; a server that ignores ranges is handled by restarting the transfer.
- Download queue is stored locally and interrupted active items restore as paused.
- Library imports user-selected local media/document files using Android's system file picker and persists the selected file list locally; it does not silently scan private or shared storage.
- Built-in local audio playback via just_audio and local video playback via video_player, with seeking and playback-speed controls.
- Unit tests for download task serialization/progress and widget tests for navigation/theme.

## Important limitations
- Downloads are for direct file URLs only and require the user to confirm they have permission to save the file. This app does not extract protected media streams, bypass DRM, authentication, paywalls, or platform restrictions.
- Download execution is currently foreground-only. Android WorkManager/background execution, notifications, robust retry scheduling and process-death transfer recovery are not implemented. Queued downloads run sequentially while the app process is active.
- Library selection is user-initiated and the selected-path index persists locally. Full MediaStore indexing, playlists, artwork scanning, metadata extraction and automatic detection of moved/deleted files remain to be implemented.
- Audio/video playback is local-file playback with basic seeking and speed controls. Background audio service, lock-screen controls, subtitles, multi-audio track selection, PiP and advanced hardware decoder controls remain to be implemented.
- Persistent browsing history and bookmarks are implemented; browser multi-tab management, private mode and desktop mode remain to be implemented. The optional clear-history setting removes saved history when the app moves to the background.
- The current release workflow is intended to analyze, test and build split-per-ABI APKs. A successful workflow run and measured APK size must be checked before calling a release verified.

## Build locally
```sh
flutter pub get
flutter analyze --fatal-infos
flutter test
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols
```

## Release signing
The CI build currently uses the default debug signing configuration for installable test artifacts. Before Play Store or public distribution, configure a private release keystore and store its credentials only in protected GitHub Actions secrets. Never commit keystore files or passwords.

## Download policy
Save only files from sources that explicitly permit downloading. A user confirmation checkbox is not a substitute for provider authorization. The app must not bypass DRM, authentication, paywalls, access controls or platform restrictions.
