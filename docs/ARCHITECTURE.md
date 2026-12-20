# Architecture

The app is organized around four user-facing areas: Browser, Downloads, Library and Settings.

Planned internal layers:
- Browser: WebView lifecycle, bookmarks, history and private sessions. The page-level media detector only reads direct HTTP(S) video files from standard HTML video/source elements and ordinary anchor links and passes them to the authorized direct-file queue; it does not parse manifests or inspect protected player internals.
- Downloads: authorized-source adapters, queue state machine, progress, pause/resume and notifications. Direct-file transfers use Dio; supported public media-page metadata/audio tasks are isolated behind `YtDlpService` and the `ytdlp_flutter` Android engine.
- Media: persistent user-selected library index, Android MediaStore indexing, folders, playlists, audio/video controllers. yt-dlp audio output is saved in app-private storage and registered in the local library.
- Platform: scoped storage, runtime permissions, background execution and Picture-in-Picture.
- Core: settings, navigation, theming and shared error handling.

## yt-dlp Android integration

- Flutter UI: `YtDlpScreen` presents URL inspection, metadata, explicit permission confirmation, audio-only download progress, cancellation and engine update.
- Domain service: `YtDlpService` validates HTTP(S) URLs, initializes the engine once, routes metadata/download/update calls and writes output under the app's private documents directory.
- Engine: `ytdlp_flutter` delegates Android work to youtubedl-android and the real yt-dlp engine. The first initialization may download/extract runtime files; Android API 24+ and `extractNativeLibs=true` are configured.
- Persistence: completed audio files are registered as Music in the local Library and playback is routed to the audio engine even when the source container uses a video-oriented extension such as WebM. `YtDlpTaskStore` persists up to 100 yt-dlp task records, and the Downloads screen displays completed, failed, cancelled and interrupted audio tasks. App startup marks any previously active task as interrupted because the wrapper does not expose durable task restoration or resume.
- Packaging: arm64-v8a only is selected to avoid bundling another large native runtime ABI. Split-per-ABI release output remains configured.
- Licensing: the Android backend includes GPL-3.0-licensed code. See [third-party notices](THIRD_PARTY_NOTICES.md) before distributing the application.

## Authorized download boundary

Never extract protected streaming URLs or bypass DRM, authentication, paywalls or platform controls. An adapter may expose only official downloadable resources for which the user and app have permission. Available formats and sizes must be supplied by that source. The current yt-dlp UI exposes metadata inspection and audio-only downloads; it does not expose cookie import, login automation, video format selection or protected-stream access.
