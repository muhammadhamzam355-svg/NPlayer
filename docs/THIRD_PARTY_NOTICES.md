# Third-party notices

NPlayer includes the following third-party components. Their licenses and notices must be preserved in source and binary distributions.

## material_ui

- Package: `material_ui` 1.14.0
- License: BSD-3-Clause.
- Purpose: Flutter Material widget library after the framework's Material/Cupertino package split.
- Upstream package page: https://pub.dev/packages/material_ui

## audio_service

- Package: `audio_service` 0.18.19
- License: MIT.
- Purpose: Android background media session, notification, lock-screen and headset controls.
- Upstream package page: https://pub.dev/packages/audio_service

## background_downloader

- Package: `background_downloader` 9.8.1
- License: BSD-3-Clause / MIT (see upstream package notices).
- Purpose: Android WorkManager-backed background file transfers and notifications.
- Upstream package page: https://pub.dev/packages/background_downloader

## ytdlp_flutter

- Package: `ytdlp_flutter` 0.1.0
- Package license: MIT
- Purpose: Flutter interface to on-device yt-dlp backends.
- Upstream package page: https://pub.dev/packages/ytdlp_flutter

## yt-dlp

- Project: yt-dlp
- License: Unlicense
- Purpose: media metadata inspection and permitted media downloads.
- Upstream project: https://github.com/yt-dlp/yt-dlp

## youtubedl-android

- Component: Android backend used by `ytdlp_flutter`
- License: GPL-3.0
- Purpose: Android execution backend, including its bundled runtime.
- Upstream project: https://github.com/yausername/youtubedl-android

## Distribution review required

The Android backend links GPL-3.0-licensed code into the application. Before distributing NPlayer, review GPL-3.0 obligations for the complete application, source availability, notices, modifications and corresponding-source delivery. Do not assume that the Flutter wrapper's MIT license changes the Android backend's license. This notice is an inventory, not legal advice.

The app does not include credentials, cookie import or authentication automation for media extraction. Users are responsible for ensuring that they have permission to save the media they submit.
