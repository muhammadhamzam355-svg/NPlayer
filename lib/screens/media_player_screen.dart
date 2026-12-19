import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';

class MediaPlayerScreen extends StatefulWidget {
  const MediaPlayerScreen({super.key, required this.path, required this.title});
  final String path;
  final String title;

  @override
  State<MediaPlayerScreen> createState() => _MediaPlayerScreenState();
}

class _MediaPlayerScreenState extends State<MediaPlayerScreen> {
  VideoPlayerController? _video;
  AudioPlayer? _audio;
  Object? _error;
  bool _isVideo = false;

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
      if (_videoExtensions.contains(extension)) {
        _isVideo = true;
        final controller = VideoPlayerController.file(File(widget.path));
        _video = controller;
        await controller.initialize();
        await controller.setLooping(false);
        if (mounted) setState(() {});
        await controller.play();
      } else if (_audioExtensions.contains(extension)) {
        final player = AudioPlayer();
        _audio = player;
        await player.setFilePath(widget.path);
        unawaited(player.play());
        if (mounted) setState(() {});
      } else {
        throw UnsupportedError('This file type is not supported by the built-in player.');
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    if (_audio != null) unawaited(_audio!.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
    body: Center(
      child: _error != null
        ? Padding(padding: const EdgeInsets.all(24), child: Text('Unable to play this file.\n$_error', textAlign: TextAlign.center))
        : _isVideo
          ? _video?.value.isInitialized == true
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                AspectRatio(aspectRatio: _video!.value.aspectRatio, child: VideoPlayer(_video!)),
                VideoProgressIndicator(_video!, allowScrubbing: true, padding: const EdgeInsets.all(16)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      iconSize: 52,
                      onPressed: () => setState(() => _video!.value.isPlaying ? _video!.pause() : _video!.play()),
                      icon: Icon(_video!.value.isPlaying ? Icons.pause_circle : Icons.play_circle),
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
            return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(onPressed: () => _audio!.seek(Duration.zero), icon: const Icon(Icons.replay)),
              IconButton(iconSize: 64, onPressed: () => playing ? _audio!.pause() : _audio!.play(), icon: Icon(playing ? Icons.pause_circle : Icons.play_circle)),
              IconButton(onPressed: () => _audio!.seek(duration), icon: const Icon(Icons.skip_next)),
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
