# Architecture

The app is organized around four user-facing areas: Browser, Downloads, Library and Settings.

Planned internal layers:
- Browser: WebView lifecycle, tab manager, bookmarks, history and private sessions.
- Downloads: authorized-source adapters, queue state machine, progress, pause/resume and notifications.
- Media: persistent user-selected library index, Android MediaStore indexing, folders, playlists, audio/video controllers.
- Platform: scoped storage, runtime permissions, background execution and Picture-in-Picture.
- Core: settings, navigation, theming and shared error handling.

## Authorized download boundary

Never extract protected streaming URLs or bypass DRM, authentication, paywalls or platform controls. An adapter may expose only official downloadable resources for which the user and app have permission. Available formats and sizes must be supplied by that source.
