# Third-party notices

NPlayer includes the following third-party components. Their licenses and notices must be preserved in source and binary distributions.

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
