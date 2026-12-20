# NPlayer

NPlayer is an Android-first Flutter media browser and offline media organizer.

## Current implementation
- Four primary destinations: Browser, Downloads, Library and Settings.
- WebView browser with HTTP/HTTPS navigation, search, back/forward, reload, loading/error states, in-memory multi-tab switching/closing, a desktop user-agent toggle, and no-history tabs. No-history tabs do not save history/bookmarks; Android WebView may still share site cookies between tabs, so this is not a fully isolated private profile. The in-browser download action detects direct MP4, M4V, MOV, WebM and OGV files exposed by standard HTML video/source elements and direct video links and sends user-authorized files to the shared download queue.
- Persistent dark/light theme preference and a dedicated settings screen with saved browser/download preferences plus clear-history and clear-bookmarks actions.
- Persistent Android-native background download queue using WorkManager through background_downloader, with one-at-a-time native queue scheduling, progress, pause/resume, cancel, retries, system notifications and persistent task recovery. Completed files are automatically indexed in the Library by media type. URL validation rejects non-HTTP(S) schemes and embedded credentials.
- On-device yt-dlp integration for public media-page metadata inspection and best-audio downloads, with progress, cancellation and a persistent task history surfaced in Downloads; successful audio files are added to the local Library.
- yt-dlp task history retains the latest 100 records and marks unfinished tasks as interrupted after an app restart; the wrapper does not expose durable resume for these jobs.
- Range-based resume when the origin server supports HTTP byte ranges; a server that ignores ranges is handled by restarting the transfer.
- Download queue is stored locally and interrupted active items restore as paused.
- Library imports user-selected local media/document files using Android's system file picker and persists the selected file list locally; it does not silently scan private or shared storage. Includes category/search filtering, persistent favorites, local music playlists, and file information/removal from the library.
- Built-in local audio playback via just_audio and local video playback via video_player, with seeking, skip controls, playback speed, audio shuffle and repeat-one controls. Library items explicitly categorized as Music use the audio engine even when stored in a WebM container.
- Unit tests for direct URL policies, browser history/bookmark cleanup, download task serialization/progress, library storage/favorites, yt-dlp task history and widget navigation/theme.

## Third-party licensing
- See [third-party notices](docs/THIRD_PARTY_NOTICES.md). The Android yt-dlp backend includes GPL-3.0-licensed youtubedl-android code; review distribution obligations before publishing builds.

## Important limitations
- Direct-file and in-browser video downloads require the user to confirm they own the media or the site explicitly permits saving. In-browser detection only reads direct video URLs exposed by standard HTML video/source elements or ordinary anchor links; it does not extract HLS/DASH manifests, blob URLs or protected player streams. yt-dlp is limited to content the user owns or is explicitly permitted to save; the app does not provide cookie import, login automation, DRM bypass, paywall bypass or access-control circumvention.
- Direct-file downloads use Android WorkManager-backed transfers and native notifications. The OS may still defer or stop background work under battery, network or storage constraints; the app reconnects to persisted transfer records on startup. Downloads are limited to authorized direct files.
- Library selection is user-initiated and the selected-path index persists locally. Full MediaStore indexing, playlist playback/queue controls, artwork scanning, metadata extraction, rename/share/delete-original-file actions and automatic detection of moved/deleted files remain to be implemented.
- Audio/video playback is local-file playback. External SRT/WebVTT subtitles and Android picture-in-picture are implemented. A dedicated background audio service, lock-screen/media-session controls, multi-audio track selection and advanced hardware decoder controls remain to be implemented.
- Persistent browsing history and bookmarks are implemented. Multi-tabs and desktop user-agent mode are implemented. No-history tabs avoid saving browser history/bookmarks but are not a fully isolated browser profile because Android WebView cookie storage can be shared. The optional clear-history setting removes saved history when the app moves to the background.
- The yt-dlp engine adds a substantial native runtime to the APK (the package documents roughly 30 MB per ABI). The app targets Android API 24+ and arm64-v8a only for this integration (to avoid bundling a second native runtime ABI). Split-per-ABI builds are enabled to avoid shipping both architectures in one APK.
- yt-dlp currently exposes metadata inspection and audio-only downloads in the app UI; video-format downloads, format selection, Android background execution and notification integration are not yet implemented.
- The current release workflow is intended to analyze, test and build split-per-ABI APKs. A successful workflow run and measured APK size must be checked before calling a release verified.

## Build locally
```sh
flutter pub get
flutter analyze --fatal-warnings
flutter test
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols
```

## Release signing
The CI build currently uses the default debug signing configuration for installable test artifacts. Before Play Store or public distribution, configure a private release keystore and store its credentials only in protected GitHub Actions secrets. Never commit keystore files or passwords.

## Download policy
Save only files from sources that explicitly permit downloading. A user confirmation checkbox is not a substitute for provider authorization. The app must not bypass DRM, authentication, paywalls, access controls or platform restrictions.
