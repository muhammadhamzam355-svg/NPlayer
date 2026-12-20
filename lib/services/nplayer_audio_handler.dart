import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

import 'background_download_runtime.dart';

class NPlayerAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  NPlayerAudioHandler() {
    equalizer = AndroidEqualizer();
    player = AudioPlayer(
      audioPipeline: AudioPipeline(androidAudioEffects: [equalizer]),
    );
    player.playbackEventStream.listen(
      _broadcastPlaybackState,
      onError: (Object error, StackTrace stackTrace) {
        playbackState.add(
          playbackState.value.copyWith(
            processingState: AudioProcessingState.error,
          ),
        );
      },
    );
    player.currentIndexStream.listen(_updateCurrentMediaItem);
  }

  static NPlayerAudioHandler? _instance;
  static Future<NPlayerAudioHandler>? _initialization;

  static NPlayerAudioHandler get instance {
    final handler = _instance;
    if (handler == null) {
      throw StateError('NPlayer audio service has not been initialized.');
    }
    return handler;
  }

  static Future<NPlayerAudioHandler> initialize() =>
      _initialization ??= AudioService.init(
        builder: () {
          final handler = NPlayerAudioHandler();
          _instance = handler;
          return handler;
        },
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'com.novaplayer.app.audio',
          androidNotificationChannelName: 'NPlayer audio playback',
          androidNotificationOngoing: true,
        ),
      );

  late final AndroidEqualizer equalizer;
  late final AudioPlayer player;
  AudioServiceRepeatMode _repeatMode = AudioServiceRepeatMode.none;
  AudioServiceShuffleMode _shuffleMode = AudioServiceShuffleMode.none;
  Timer? _sleepTimer;
  DateTime? _sleepTimerDeadline;

  Future<void> playFile(String path, String title) async {
    try {
      await BackgroundDownloadRuntime.requestNotificationPermission();
    } catch (_) {
      // Audio playback remains available if notification permission is denied.
    }
    _repeatMode = AudioServiceRepeatMode.none;
    _shuffleMode = AudioServiceShuffleMode.none;
    await player.setLoopMode(LoopMode.off);
    await player.setShuffleModeEnabled(false);
    final item = MediaItem(id: path, title: title, album: 'NPlayer');
    queue.add([item]);
    mediaItem.add(item);
    await player.setAudioSource(_audioSource(path));
    _updateCurrentMediaItem(player.currentIndex);
    await player.play();
  }

  Future<void> playPlaylist(
    List<String> paths,
    String playlistName, {
    List<String>? titles,
  }) async {
    if (paths.isEmpty) return;
    try {
      await BackgroundDownloadRuntime.requestNotificationPermission();
    } catch (_) {
      // Audio playback remains available if notification permission is denied.
    }
    final items = paths.asMap().entries
        .map(
          (entry) => MediaItem(
            id: entry.value,
            title: titles != null && entry.key < titles.length
                ? titles[entry.key]
                : entry.value.split('/').last,
            album: playlistName,
          ),
        )
        .toList(growable: false);
    queue.add(items);
    mediaItem.add(items.first);
    await player.setAudioSource(
      ConcatenatingAudioSource(
        children: paths.map(_audioSource).toList(),
      ),
    );
    _updateCurrentMediaItem(player.currentIndex);
    await player.play();
  }

  AudioSource _audioSource(String path) => path.startsWith('content://')
      ? AudioSource.uri(Uri.parse(path))
      : AudioSource.file(path);

  void _updateCurrentMediaItem(int? index) {
    if (index == null) return;
    final items = queue.value;
    final sequence = player.sequence;
    if (index >= 0 && index < items.length) {
      final duration = sequence != null && index < sequence.length
          ? sequence[index].duration
          : null;
      mediaItem.add(items[index].copyWith(duration: duration));
    }
  }

  void _broadcastPlaybackState(PlaybackEvent event) {
    final controls = <MediaControl>[
      MediaControl.skipToPrevious,
      player.playing ? MediaControl.pause : MediaControl.play,
      MediaControl.skipToNext,
      MediaControl.stop,
    ];
    playbackState.add(
      PlaybackState(
        controls: controls,
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: const {
          ProcessingState.idle: AudioProcessingState.idle,
          ProcessingState.loading: AudioProcessingState.loading,
          ProcessingState.buffering: AudioProcessingState.buffering,
          ProcessingState.ready: AudioProcessingState.ready,
          ProcessingState.completed: AudioProcessingState.completed,
        }[player.processingState]!,
        playing: player.playing,
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
        queueIndex: event.currentIndex,
        repeatMode: _repeatMode,
        shuffleMode: _shuffleMode,
      ),
    );
  }

  @override
  Future<void> play() => player.play();

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> stop() async {
    await player.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> skipToNext() => player.seekToNext();

  @override
  Future<void> skipToPrevious() => player.seekToPrevious();

  @override
  Future<void> skipToQueueItem(int index) =>
      player.seek(Duration.zero, index: index);

  @override
  Future<void> setSpeed(double speed) => player.setSpeed(speed);

  void startSleepTimer(Duration duration) {
    _sleepTimer?.cancel();
    _sleepTimerDeadline = DateTime.now().add(duration);
    _sleepTimer = Timer(duration, () async {
      _sleepTimer = null;
      _sleepTimerDeadline = null;
      await pause();
    });
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerDeadline = null;
  }

  Duration? get sleepTimerRemaining {
    final deadline = _sleepTimerDeadline;
    if (deadline == null) return null;
    final remaining = deadline.difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  Future<void> setEqualizerEnabled(bool enabled) =>
      equalizer.setEnabled(enabled);

  Future<void> setLoopMode(LoopMode mode) async {
    _repeatMode = switch (mode) {
      LoopMode.one => AudioServiceRepeatMode.one,
      LoopMode.all => AudioServiceRepeatMode.all,
      LoopMode.off => AudioServiceRepeatMode.none,
    };
    await player.setLoopMode(mode);
    _broadcastPlaybackState(player.playbackEvent);
  }

  Future<void> setShuffleEnabled(bool enabled) => setShuffleMode(
        enabled ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none,
      );

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    final mode = switch (repeatMode) {
      AudioServiceRepeatMode.one => LoopMode.one,
      AudioServiceRepeatMode.all || AudioServiceRepeatMode.group => LoopMode.all,
      _ => LoopMode.off,
    };
    await setLoopMode(mode);
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    _shuffleMode = shuffleMode;
    await player.setShuffleModeEnabled(shuffleMode != AudioServiceShuffleMode.none);
    _broadcastPlaybackState(player.playbackEvent);
  }
}
