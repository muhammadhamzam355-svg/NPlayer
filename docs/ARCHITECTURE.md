# Architecture

The app is organized around four user-facing areas: Browser, Downloads, Library and Settings.

Planned internal layers:
- Browser: WebView lifecycle, tab manager, bookmarks, history and private sessions.
- Downloads: authorized-source adapters, queue state machine, progress, pause/resume and notifications. Direct-file transfers use Dio; supported public media-page metadata/audio tasks are isolated behind `YtDlpService` and the `ytdlp_flutter` Android engine.
- Media: persistent user-selected library index, Android MediaStore indexing, folders, playlists, audio/video controllers. yt-dlp audio output is saved in app-private storage and registered in the local library.
- Platform: scoped storage, runtime permissions, background execution and Picture-in-Picture.
- Core: settings, navigation, theming and shared error handling.

## Authorized download boundary

Never extract protected streaming URLs or bypass DRM, authentication, paywalls or platform controls. An adapter may expose only official downloadable resources for which the user and app have permission. Available formats and sizes must be supplied by that source. The current yt-dlp UI exposes metadata inspection and audio-only downloads; it does not expose cookie import, login automation, video format selection or protected-stream access.
