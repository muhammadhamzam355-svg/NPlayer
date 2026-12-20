import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

class PlaylistPlayerScreen extends StatefulWidget {
  const PlaylistPlayerScreen({
    super.key,
    required this.title,
    required this.paths,
  });

  final String title;
  final List<String> paths;

  @override
  State<PlaylistPlayerScreen> createState() => _PlaylistPlayerScreenState();
}

class _PlaylistPlayerScreenState extends State<PlaylistPlayerScreen> {
  late final AudioPlayer _player = AudioPlayer();
  Object? _error;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      final files = widget.paths.where((path) => File(path).existsSync()).toList();
      if (files.isEmpty) {
        throw StateError('No available audio files were found in this playlist.');
      }
      await _player.setAudioSource(
        ConcatenatingAudioSource(
          children: files.map((path) => AudioSource.file(path)).toList(),
        ),
      );
      if (!mounted) return;
      setState(() => _ready = true);
      unawaited(_player.play());
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  String _name(String path) => path.split(Platform.pathSeparator).last;

  String _time(Duration value) =>
      '${value.inMinutes.remainder(60).toString().padLeft(2, '0')}:'
      '${value.inSeconds.remainder(60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Playlist could not be played.\n$_error'),
              ),
            )
          : !_ready
              ? const Center(child: CircularProgressIndicator())
              : StreamBuilder<int?>(
                  stream: _player.currentIndexStream,
                  builder: (context, indexSnapshot) {
                    final index = indexSnapshot.data ?? 0;
                    final current = index >= 0 && index < widget.paths.length
                        ? widget.paths[index]
                        : widget.paths.first;
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.album_rounded,
                              size: 112, color: Color(0xFF8B5CF6)),
                          const SizedBox(height: 20),
                          Text(
                            _name(current),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 20),
                          StreamBuilder<Duration?>(
                            stream: _player.durationStream,
                            builder: (context, durationSnapshot) {
                              final duration = durationSnapshot.data ?? Duration.zero;
                              return StreamBuilder<Duration>(
                                stream: _player.positionStream,
                                builder: (context, positionSnapshot) {
                                  final position = positionSnapshot.data ?? Duration.zero;
                                  final max = duration.inMilliseconds.toDouble();
                                  final value = max <= 0
                                      ? 0.0
                                      : position.inMilliseconds
                                          .clamp(0, duration.inMilliseconds)
                                          .toDouble();
                                  return Column(
                                    children: [
                                      Slider(
                                        value: value,
                                        max: max <= 0 ? 1 : max,
                                        onChanged: max <= 0
                                            ? null
                                            : (next) => _player.seek(
                                                  Duration(milliseconds: next.round()),
                                                ),
                                      ),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(_time(position)),
                                          Text(_time(duration)),
                                        ],
                                      ),
                                    ],
                                  );
                                },
                              );
                            },
                          ),
                          const SizedBox(height: 12),
                          StreamBuilder<PlayerState>(
                            stream: _player.playerStateStream,
                            builder: (context, stateSnapshot) {
                              final playing = stateSnapshot.data?.playing ?? false;
                              return Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  IconButton(
                                    tooltip: 'Shuffle',
                                    onPressed: () => _player.setShuffleModeEnabled(
                                      !_player.shuffleModeEnabled,
                                    ),
                                    icon: const Icon(Icons.shuffle),
                                  ),
                                  IconButton(
                                    tooltip: 'Previous track',
                                    onPressed: _player.hasPrevious
                                        ? _player.seekToPrevious
                                        : null,
                                    icon: const Icon(Icons.skip_previous_rounded),
                                  ),
                                  IconButton(
                                    iconSize: 64,
                                    onPressed: () =>
                                        playing ? _player.pause() : _player.play(),
                                    icon: Icon(
                                      playing
                                          ? Icons.pause_circle_filled
                                          : Icons.play_circle_fill,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Next track',
                                    onPressed:
                                        _player.hasNext ? _player.seekToNext : null,
                                    icon: const Icon(Icons.skip_next_rounded),
                                  ),
                                  IconButton(
                                    tooltip: 'Repeat playlist',
                                    onPressed: () => _player.setLoopMode(
                                      _player.loopMode == LoopMode.all
                                          ? LoopMode.off
                                          : LoopMode.all,
                                    ),
                                    icon: const Icon(Icons.repeat),
                                  ),
                                ],
                              );
                            },
                          ),
                          const Divider(height: 32),
                          Expanded(
                            child: ListView.builder(
                              itemCount: widget.paths.length,
                              itemBuilder: (context, itemIndex) => ListTile(
                                leading: Icon(
                                  itemIndex == index
                                      ? Icons.equalizer_rounded
                                      : Icons.music_note_rounded,
                                ),
                                title: Text(
                                  _name(widget.paths[itemIndex]),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                selected: itemIndex == index,
                                onTap: () => _player.seek(Duration.zero,
                                    index: itemIndex),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
