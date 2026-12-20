# Changelog

## 0.4.0+4

- Added on-device yt-dlp metadata inspection for supported public media pages.
- Added best-audio download with progress, ETA, cancellation and automatic Library registration.
- Added manual Android yt-dlp engine update action.
- Added HTTP(S) URL validation and regression tests.
- Added explicit media kind metadata so downloaded audio is classified as Music even when its container is WebM.
- Reduced native yt-dlp packaging to arm64-v8a to avoid bundling an additional large ABI runtime.
- Improved direct-download queue pause/resume coordination and stream disposal safety.
- Added third-party license inventory and documented GPL-3.0 distribution review requirements.

### Known limitations

- yt-dlp UI currently supports metadata inspection and audio-only downloads; video downloads and format selection are not exposed.
- yt-dlp jobs are not yet persisted in the Downloads queue while in progress.
- Background downloads and Android notifications remain unimplemented.
- A release build and test run are still required before the APK can be considered verified.


## 0.4.0+4 follow-up
- Added persistent yt-dlp task history in the Downloads screen.
- Added recovery labeling for unfinished yt-dlp tasks after app restart.
- Added serialization and persistence/recovery tests for yt-dlp task records.
- Improved local audio controls with 10-second seek, shuffle and repeat-one; audio-only WebM outputs now route to the audio player.
- Updated app version text and guarded player initialization against disposal during asynchronous setup.
- Kept the yt-dlp wrapper's current audio-only and non-resumable limitations explicit.

- Added browser-page detection for direct MP4/M4V/MOV/WebM/OGV media elements and ordinary direct video links, with strict URL filtering and authorization confirmation.
- Added policy tests rejecting manifests, blob/data URLs and credential-bearing URLs.
