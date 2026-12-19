# NovaPlayer

NovaPlayer is an original Flutter Android application with a real WebView browser foundation and a four-destination interface.

## Implemented in this milestone
- Android Flutter project foundation and CI pipeline.
- Real HTTP/HTTPS WebView navigation, address/search input, progress, back/forward/reload and main-frame error handling.
- Four primary destinations: Browser, Downloads, Library and Settings.
- Persisted dark/light theme preference.
- Android release CI builds split-per-ABI APKs and reports each artifact size.
- Widget tests for navigation and persisted theme.

## Not yet implemented
The Downloads and Library pages are currently UI foundations. A production download queue, authorized source adapters, local media indexing, video/audio playback, playlists, notifications, and complete privacy controls still require implementation and device testing. Do not treat these placeholders as working features.

## Download policy
Only save media through official/authorized mechanisms. Do not bypass DRM, authentication, paywalls, access controls or platform restrictions. Do not scrape protected player internals. Format choices must be supplied by an authorized provider.

## Build
```sh
flutter pub get
flutter analyze --fatal-infos
flutter test
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols
```

Split APKs target individual CPU architectures and are smaller than a universal APK. Actual size depends on Flutter engine, plugins, ABI and build toolchain; CI reports measured sizes rather than promising a fixed size.
