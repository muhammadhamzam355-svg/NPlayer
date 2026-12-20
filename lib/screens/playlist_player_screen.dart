import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:just_audio/just_audio.dart';

import '../services/nplayer_audio_handler.dart';

class PlaylistPlayerScreen extends StatefulWidget {
  const PlaylistPlayerScreen({
    super.key,
    required this.title,
    required this.paths,
    this.titles = const [],
  });

  final String title;
  final List<String> paths;
  final List<String> titles;

  @override
  State<PlaylistPlayerScreen> createState() => _PlaylistPlayerScreenState();
}

class _PlaylistPlayerScreenState extends State<PlaylistPlayerScreen> {
  late final AudioPlayer _player = NPlayerAudioHandler.instance.player;
  Object? _error;
  bool _ready = false;
  List<String> _paths = const [];
  List<String> _titles = const [];

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      final validEntries = widget.paths.asMap().entries.where((entry) =>
          entry.value.startsWith('content://') || File(entry.value).existsSync()).toList();
      final files = validEntries.map((entry) => entry.value).toList();
      final titles = validEntries.map((entry) =>
          entry.key < widget.titles.length ? widget.titles[entry.key] : _name(entry.value)).toList();
      if (files.isEmpty) {
        throw StateError('No available audio files were found in this playlist.');
      }
      await NPlayerAudioHandler.instance.playPlaylist(files, widget.title, titles: titles);
      if (!mounted) return;
      setState(() {
        _paths = files;
        _titles = titles;
        _ready = true;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  String _name(String path) => path.split(Platform.pathSeparator).last;

  String _time(Duration value) =>
      '${value.inMinutes.remainder(60).toString().padLeft(2, '0')}:'
      '${value.inSeconds.remainder(60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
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
                    minutes == 0
                        ? 'Sleep timer cancelled.'
                        : 'Playback will pause in $minutes minutes.',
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
          ),
        ],
      ),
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
                    final currentIndex = index.clamp(0, _paths.length - 1).toInt();
                    final current = _paths[currentIndex];
                    final currentTitle = currentIndex < _titles.length
                        ? _titles[currentIndex]
                        : _name(current);
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.album_rounded,
                              size: 112, color: Color(0xFF8B5CF6)),
                          const SizedBox(height: 20),
                          Text(
                            currentTitle,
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
                                    onPressed: () => NPlayerAudioHandler.instance.setShuffleEnabled(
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
                                    onPressed: () => NPlayerAudioHandler.instance.setLoopMode(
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
                              itemCount: _paths.length,
                              itemBuilder: (context, itemIndex) => ListTile(
                                leading: Icon(
                                  itemIndex == index
                                      ? Icons.equalizer_rounded
                                      : Icons.music_note_rounded,
                                ),
                                title: Text(
                                  itemIndex < _titles.length ? _titles[itemIndex] : _name(_paths[itemIndex]),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                selected: itemIndex == index,
                                onTap: () => _player.seek(Duration.zero, index: itemIndex),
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
