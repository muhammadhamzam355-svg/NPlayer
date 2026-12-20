import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import 'package:material_ui/material_ui.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter/services.dart';

import '../services/subtitle_parser.dart';
import '../services/nplayer_audio_handler.dart';

class MediaPlayerScreen extends StatefulWidget {
  const MediaPlayerScreen({
    super.key,
    required this.path,
    required this.title,
    this.forceAudio = false,
    this.forceVideo = false,
  });
  final String path;
  final String title;
  final bool forceAudio;
  final bool forceVideo;

  @override
  State<MediaPlayerScreen> createState() => _MediaPlayerScreenState();
}

class _MediaPlayerScreenState extends State<MediaPlayerScreen> {
  VideoPlayerController? _video;
  AudioPlayer? _audio;
  Object? _error;
  bool _isVideo = false;
  List<SubtitleCue> _subtitles = const [];
  static const _pipChannel = MethodChannel('com.novaplayer.app/pip');

  static const _videoExtensions = {'mp4', 'm4v', 'mov', 'webm', 'mkv', '3gp'};
  static const _audioExtensions = {'mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac', 'opus'};

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    final extension = widget.path.split('.').last.toLowerCase();
    try {
      if (widget.forceAudio || _audioExtensions.contains(extension)) {
        final handler = NPlayerAudioHandler.instance;
        _audio = handler.player;
        await handler.playFile(widget.path, widget.title);
        if (!mounted) return;
        setState(() {});
      } else if (widget.forceVideo || _videoExtensions.contains(extension)) {
        await NPlayerAudioHandler.instance.pause();
        _isVideo = true;
        final options = VideoPlayerOptions(allowBackgroundPlayback: true);
        final controller = widget.path.startsWith('content://')
            ? VideoPlayerController.contentUri(Uri.parse(widget.path), videoPlayerOptions: options)
            : VideoPlayerController.file(File(widget.path), videoPlayerOptions: options);
        _video = controller;
        controller.addListener(_onVideoChanged);
        await controller.initialize();
        await controller.setLooping(false);
        if (!mounted) return;
        setState(() {});
        await controller.play();
      } else {
        throw UnsupportedError('This file type is not supported by the built-in player.');
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  void _onVideoChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _video?.removeListener(_onVideoChanged);
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        if (_isVideo) ...[
          IconButton(
            tooltip: 'Load subtitles',
            onPressed: _selectSubtitles,
            icon: const Icon(Icons.subtitles_outlined),
          ),
          IconButton(
            tooltip: 'Picture-in-picture',
            onPressed: _enterPictureInPicture,
            icon: const Icon(Icons.picture_in_picture_alt_outlined),
          ),
        ],
      ],
    ),
    body: Center(
      child: _error != null
        ? Padding(padding: const EdgeInsets.all(24), child: Text('Unable to play this file.\n$_error', textAlign: TextAlign.center))
        : _isVideo
          ? _video?.value.isInitialized == true
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                AspectRatio(
                  aspectRatio: _video!.value.aspectRatio,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      VideoPlayer(_video!),
                      if (_subtitleAt(_video!.value.position) case final cue?)
                        Positioned(
                          left: 12,
                          right: 12,
                          bottom: 22,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              child: Text(
                                cue.text,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                VideoProgressIndicator(_video!, allowScrubbing: true, padding: const EdgeInsets.all(16)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Back 10 seconds',
                      onPressed: () => _seekVideo(-10),
                      icon: const Icon(Icons.replay_10),
                    ),
                    IconButton(
                      iconSize: 52,
                      onPressed: () => _video!.value.isPlaying ? _video!.pause() : _video!.play(),
                      icon: Icon(_video!.value.isPlaying ? Icons.pause_circle : Icons.play_circle),
                    ),
                    IconButton(
                      tooltip: 'Forward 10 seconds',
                      onPressed: () => _seekVideo(10),
                      icon: const Icon(Icons.forward_10),
                    ),
                    PopupMenuButton<double>(
                      tooltip: 'Playback speed',
                      onSelected: (speed) => _video!.setPlaybackSpeed(speed),
                      itemBuilder: (_) => [
                        for (final speed in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                          PopupMenuItem(
                            value: speed,
                            child: Text('${speed}x'),
                          ),
                      ],
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Row(
                          children: [Icon(Icons.speed), SizedBox(width: 4), Text('Speed')],
                        ),
                      ),
                    ),
                  ],
                ),
              ])
            : const CircularProgressIndicator()
          : _audio != null
            ? _audioControls()
            : const CircularProgressIndicator(),
    ),
  );

  Future<void> _selectSubtitles() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['srt', 'vtt'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final selected = result.files.single;
      final source = selected.bytes != null
          ? utf8.decode(selected.bytes!)
          : selected.path == null
              ? ''
              : await File(selected.path!).readAsString();
      final cues = SubtitleParser.parse(source);
      if (cues.isEmpty) {
        throw const FormatException('No valid subtitle cues were found.');
      }
      if (mounted) {
        setState(() => _subtitles = cues);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Loaded ${cues.length} subtitle cues.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not load subtitles: $error')),
        );
      }
    }
  }

  Future<void> _showEqualizer() async {
    final handler = NPlayerAudioHandler.instance;
    try {
      final parameters = await handler.equalizer.parameters;
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheet) => StatefulBuilder(
          builder: (context, setSheetState) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Equalizer', style: Theme.of(context).textTheme.titleLarge),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enable equalizer'),
                    value: handler.equalizer.enabled,
                    onChanged: (enabled) async {
                      await handler.setEqualizerEnabled(enabled);
                      setSheetState(() {});
                    },
                  ),
                  for (final band in parameters.bands)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          band.centerFrequency < 250
                              ? 'Bass · ${band.centerFrequency.round()} Hz'
                              : '${band.centerFrequency.round()} Hz',
                        ),
                        Slider(
                          min: parameters.minDecibels,
                          max: parameters.maxDecibels,
                          value: band.gain
                              .clamp(parameters.minDecibels, parameters.maxDecibels)
                              .toDouble(),
                          onChanged: (gain) async {
                            await band.setGain(gain);
                            setSheetState(() {});
                          },
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Equalizer is unavailable: $error')),
        );
      }
    }
  }

  SubtitleCue? _subtitleAt(Duration position) =>
      SubtitleParser.at(_subtitles, position);

  Future<void> _enterPictureInPicture() async {
    if (!Platform.isAndroid) return;
    final controller = _video;
    if (controller == null || !controller.value.isPlaying) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Start video playback before entering picture-in-picture.')),
      );
      return;
    }
    try {
      final entered = await _pipChannel.invokeMethod<bool>(
        'enterPictureInPicture',
        {'width': 16, 'height': 9},
      );
      if (entered != true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Picture-in-picture is not available on this device.')),
        );
      }
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not enter picture-in-picture: ${error.message ?? error.code}')),
        );
      }
    }
  }

  Future<void> _seekVideo(int seconds) async {
    final controller = _video;
    if (controller == null || !controller.value.isInitialized) return;
    final target = controller.value.position + Duration(seconds: seconds);
    final bounded = target < Duration.zero
        ? Duration.zero
        : target > controller.value.duration
            ? controller.value.duration
            : target;
    await controller.seekTo(bounded);
  }

  Widget _audioControls() => StreamBuilder<Duration?>(
    stream: _audio!.durationStream,
    builder: (context, durationSnapshot) {
      final duration = durationSnapshot.data ?? Duration.zero;
      return Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.album_rounded, size: 120, color: Color(0xFF8B5CF6)),
        const SizedBox(height: 20),
        Text(widget.title, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: 18),
        StreamBuilder<Duration>(
          stream: _audio!.positionStream,
          builder: (context, positionSnapshot) {
            final position = positionSnapshot.data ?? Duration.zero;
            final max = duration.inMilliseconds.toDouble();
            return Column(children: [
              Slider(
                value: max <= 0 ? 0 : position.inMilliseconds.clamp(0, duration.inMilliseconds).toDouble(),
                max: max <= 0 ? 1 : max,
                onChanged: max <= 0 ? null : (value) => _audio!.seek(Duration(milliseconds: value.round())),
              ),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(_time(position)), Text(_time(duration))]),
            ]);
          },
        ),
        StreamBuilder<PlayerState>(
          stream: _audio!.playerStateStream,
          builder: (context, snapshot) {
            final playing = snapshot.data?.playing ?? false;
            return Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
              StreamBuilder<bool>(
                stream: _audio!.shuffleModeEnabledStream,
                builder: (context, shuffleSnapshot) {
                  final enabled = shuffleSnapshot.data ?? false;
                  return IconButton(
                    tooltip: enabled ? 'Disable shuffle' : 'Enable shuffle',
                    onPressed: () => NPlayerAudioHandler.instance.setShuffleEnabled(!enabled),
                    color: enabled ? Theme.of(context).colorScheme.primary : null,
                    icon: const Icon(Icons.shuffle),
                  );
                },
              ),
              IconButton(
                tooltip: 'Back 10 seconds',
                onPressed: () => _audio!.seek(Duration(
                  milliseconds: (_audio!.position.inMilliseconds - 10000)
                      .clamp(0, duration.inMilliseconds)
                      .toInt(),
                )),
                icon: const Icon(Icons.replay_10),
              ),
              IconButton(iconSize: 64, onPressed: () => playing ? _audio!.pause() : _audio!.play(), icon: Icon(playing ? Icons.pause_circle : Icons.play_circle)),
              IconButton(
                tooltip: 'Forward 10 seconds',
                onPressed: () => _audio!.seek(Duration(
                  milliseconds: (_audio!.position.inMilliseconds + 10000)
                      .clamp(0, duration.inMilliseconds)
                      .toInt(),
                )),
                icon: const Icon(Icons.forward_10),
              ),
              StreamBuilder<LoopMode>(
                stream: _audio!.loopModeStream,
                builder: (context, loopSnapshot) {
                  final enabled = loopSnapshot.data == LoopMode.one;
                  return IconButton(
                    tooltip: enabled ? 'Disable repeat one' : 'Repeat current track',
                    onPressed: () => NPlayerAudioHandler.instance.setLoopMode(enabled ? LoopMode.off : LoopMode.one),
                    color: enabled ? Theme.of(context).colorScheme.primary : null,
                    icon: const Icon(Icons.repeat_one),
                  );
                },
              ),
              IconButton(
                tooltip: 'Equalizer and bass',
                onPressed: _showEqualizer,
                icon: const Icon(Icons.equalizer),
              ),
              PopupMenuButton<int>(
                tooltip: 'Sleep timer',
                onSelected: (minutes) {
                  final handler = NPlayerAudioHandler.instance;
                  if (minutes == 0) {
                    handler.cancelSleepTimer();
                  } else {
                    handler.startSleepTimer(Duration(minutes: minutes));
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        minutes == 0 ? 'Sleep timer cancelled.' : 'Playback will pause in $minutes minutes.',
                      ),
                    ),
                  );
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 0, child: Text('Cancel timer')),
                  PopupMenuItem(value: 15, child: Text('15 minutes')),
                  PopupMenuItem(value: 30, child: Text('30 minutes')),
                  PopupMenuItem(value: 45, child: Text('45 minutes')),
                  PopupMenuItem(value: 60, child: Text('60 minutes')),
                  PopupMenuItem(value: 90, child: Text('90 minutes')),
                ],
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.timer_outlined),
                ),
              ),
              PopupMenuButton<double>(
                tooltip: 'Playback speed',
                onSelected: (speed) => _audio!.setSpeed(speed),
                itemBuilder: (_) => [
                  for (final speed in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                    PopupMenuItem(value: speed, child: Text('${speed}x')),
                ],
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.speed),
                ),
              ),
            ]);
          },
        ),
      ]));
    },
  );

  String _time(Duration value) => '${value.inMinutes.remainder(60).toString().padLeft(2, '0')}:${value.inSeconds.remainder(60).toString().padLeft(2, '0')}';
}
