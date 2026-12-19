# NovaPlayer

NovaPlayer is an original Android-first browser, authorized media downloader and offline media library.

## Current foundation
- Flutter + Dart application
- Exactly four bottom destinations: Browser, Downloads, Library, Settings
- Dark/light theme toggle
- Browser discovery dashboard and address entry
- Download and media-library empty states
- Settings dashboard
- Download-format selector preview (not connected to any source yet)

## Download safety
Downloads must use an official, authorized source mechanism. Never bypass DRM, authentication, paywalls, access controls, or platform restrictions. Resolution/format options must come from the authorized provider, not be guessed or scraped from protected player internals.

## Run locally
```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

## Roadmap
1. WebView browser, tabs, bookmarks and history
2. Authorized-source download adapters and task queue
3. Local media indexing and storage management
4. Video/audio playback, playlists and background audio
5. Android CI, integration tests and release build
