import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/library_entry.dart';
import '../services/library_store.dart';
import '../services/playlist_store.dart';
import '../services/media_store_scanner.dart';
import 'media_player_screen.dart';
import 'playlist_player_screen.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  late final Future<LibraryStore> _storeFuture = LibraryStore.create();
  late final Future<PlaylistStore> _playlistFuture = PlaylistStore.create();
  LibraryStore? _store;
  List<LibraryEntry> _entries = const [];
  String _filter = 'All';
  bool _favoritesOnly = false;
  String _query = '';

  static const _video = {'mp4', 'm4v', 'mov', 'webm', 'mkv', '3gp'};
  static const _audio = {'mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac', 'opus'};
  static const _images = {'jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'};
  static const _docs = {'pdf', 'txt', 'doc', 'docx', 'ppt', 'pptx', 'xls', 'xlsx'};

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _scanDevice() async {
    try {
      final store = _store;
      if (store == null) return;
      final scanned = await MediaStoreScanner.scan();
      await store.addAll(scanned);
      if (!mounted) return;
      setState(() => _entries = store.entries);
      _message(
        scanned.isEmpty
            ? 'No accessible media was found on this device.'
            : 'Indexed ${scanned.length} device media items.',
      );
    } catch (error) {
      if (mounted) _message('Device media scan failed: $error');
    }
  }

  Future<void> _scanFolder() async {
    try {
      final selectedPath = await FilePicker.platform.getDirectoryPath(
        dialogTitle: 'Choose a media folder to scan',
      );
      if (selectedPath == null || !mounted) return;
      final root = Directory(selectedPath);
      if (!await root.exists()) {
        throw FileSystemException('The selected folder is not accessible.', selectedPath);
      }
      final store = _store;
      if (store == null) return;
      final entries = <LibraryEntry>[];
      var truncated = false;
      await for (final entity in root.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        final extension = entity.path.split('.').last.toLowerCase();
        if (!_video.contains(extension) &&
            !_audio.contains(extension) &&
            !_images.contains(extension) &&
            !_docs.contains(extension)) {
          continue;
        }
        final stat = await entity.stat();
        if (stat.type != FileSystemEntityType.file) continue;
        final kind = _video.contains(extension)
            ? 'Videos'
            : _audio.contains(extension)
                ? 'Music'
                : _images.contains(extension)
                    ? 'Images'
                    : 'Documents';
        entries.add(
          LibraryEntry(
            path: entity.path,
            name: entity.uri.pathSegments.last,
            size: stat.size,
            extension: extension,
            addedAt: DateTime.now(),
            kind: kind,
          ),
        );
        if (entries.length >= 5000) {
          truncated = true;
          break;
        }
      }
      await store.addAll(entries);
      if (!mounted) return;
      _message(
        entries.isEmpty
            ? 'No supported media found in that folder.'
            : 'Scanned ${entries.length} media files${truncated ? ' (first 5,000)' : ''}.',
      );
      if (mounted) setState(() => _entries = store.entries);
    } catch (error) {
      if (mounted) _message('Folder scan failed: $error');
    }
  }

  Future<void> _import() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: [..._video, ..._audio, ..._images, ..._docs],
        withData: false,
      );
      if (result == null || !mounted) return;
      final store = _store;
      if (store == null) return;
      final now = DateTime.now();
      final imported = result.files
          .where((file) => file.path != null)
          .map((file) => LibraryEntry(
                path: file.path!,
                name: file.name,
                size: file.size,
                extension: file.extension?.toLowerCase() ?? '',
                addedAt: now,
              ))
          .toList();
      await store.addAll(imported);
      if (!mounted) return;
      setState(() => _entries = store.entries);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${imported.length} file(s) added to your library.')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not import files: $error')),
        );
      }
    }
  }

  String _category(LibraryEntry file) {
    if (file.kind != null) return file.kind!;
    if (_video.contains(file.extension)) return 'Videos';
    if (_audio.contains(file.extension)) return 'Music';
    if (_images.contains(file.extension)) return 'Images';
    return 'Documents';
  }

  Future<void> _addToPlaylist(LibraryEntry file) async {
    final playlists = await _playlistFuture;
    if (!mounted) return;
    final selected = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(title: Text('Add to playlist')),
          for (final name in playlists.playlists.keys)
            ListTile(leading: const Icon(Icons.queue_music), title: Text(name), onTap: () => Navigator.pop(sheet, name)),
          ListTile(leading: const Icon(Icons.add), title: const Text('Create playlist'), onTap: () => Navigator.pop(sheet, '__create__')),
        ]),
      ),
    );
    if (selected == null) return;
    var target = selected;
    if (selected == '__create__') {
      final controller = TextEditingController();
      final name = await showDialog<String>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('New playlist'),
          content: TextField(controller: controller, autofocus: true, decoration: const InputDecoration(labelText: 'Playlist name')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialog, controller.text.trim()), child: const Text('Create')),
          ],
        ),
      );
      controller.dispose();
      if (name == null || name.trim().isEmpty) return;
      try {
        await playlists.createPlaylist(name);
        target = name.trim();
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
        return;
      }
    }
    await playlists.add(target, file.path);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Added to ' + target + '.')));
  }

  Future<void> _managePlaylists() async {
    final playlists = await _playlistFuture;
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: SizedBox(height: 420, child: Column(children: [
          const ListTile(title: Text('Music playlists')),
          Expanded(
            child: playlists.playlists.isEmpty
                ? const Center(child: Text('No playlists yet. Add a music file to create one.'))
                : ListView(children: [
                    for (final entry in playlists.playlists.entries)
                      ListTile(
                        leading: const Icon(Icons.queue_music),
                        title: Text(entry.key),
                        subtitle: Text(entry.value.length.toString() + ' track(s)'),
                        onTap: () => _playPlaylist(entry.key, entry.value),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'Playlist options',
                          onSelected: (action) async {
                            if (action == 'tracks') {
                              await _managePlaylistTracks(entry.key);
                            } else if (action == 'delete') {
                              await playlists.delete(entry.key);
                              if (sheet.mounted) Navigator.pop(sheet);
                              if (mounted) await _managePlaylists();
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'tracks', child: Text('Manage tracks')),
                            PopupMenuItem(value: 'delete', child: Text('Delete playlist')),
                          ],
                        ),
                      ),
                  ]),
          ),
        ])),
      ),
    );
  }

  Future<void> _managePlaylistTracks(String name) async {
    final playlists = await _playlistFuture;
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => StatefulBuilder(
        builder: (context, setSheetState) {
          final tracks = playlists.playlists[name] ?? const <String>[];
          return SafeArea(
            child: SizedBox(
              height: 420,
              child: Column(
                children: [
                  ListTile(title: Text(name), subtitle: const Text('Manage playlist tracks')),
                  Expanded(
                    child: tracks.isEmpty
                        ? const Center(child: Text('This playlist is empty.'))
                        : ListView(
                            children: [
                              for (final path in tracks)
                                ListTile(
                                  leading: const Icon(Icons.music_note),
                                  title: Text(
                                    path.split(Platform.pathSeparator).last,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: IconButton(
                                    tooltip: 'Remove track',
                                    icon: const Icon(Icons.remove_circle_outline),
                                    onPressed: () async {
                                      await playlists.remove(name, path);
                                      setSheetState(() {});
                                    },
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _playPlaylist(String name, List<String> paths) async {
    final audioPaths = <String>[];
    final titles = <String>[];
    for (final path in paths) {
      LibraryEntry? match;
      for (final entry in _entries) {
        if (entry.path == path) {
          match = entry;
          break;
        }
      }
      final extension = match?.extension ??
          (path.contains('.') ? path.split('.').last.toLowerCase() : '');
      final available = path.startsWith('content://') || File(path).existsSync();
      if (_audio.contains(extension) && available) {
        audioPaths.add(path);
        titles.add(match?.name ?? path.split(Platform.pathSeparator).last);
      }
    }
    if (audioPaths.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This playlist has no available audio tracks.')),
        );
      }
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlaylistPlayerScreen(
          title: name,
          paths: audioPaths,
          titles: titles,
        ),
      ),
    );
  }

  Future<void> _toggleFavorite(LibraryEntry file) async {
    final store = _store;
    if (store == null) return;
    await store.update(LibraryEntry(path:file.path,name:file.name,size:file.size,extension:file.extension,addedAt:file.addedAt,kind:file.kind,favorite:!file.favorite));
    if (mounted) setState(() => _entries = store.entries);
  }

  Future<void> _remove(LibraryEntry file) async {
    final store = _store;
    if (store == null) return;
    await store.remove(file.path);
    if (mounted) setState(() => _entries = store.entries);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<LibraryStore>(
        future: _storeFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _emptyState('Library unavailable', snapshot.error.toString());
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final store = _store ??= snapshot.data!;
          if (_entries.isEmpty && store.entries.isNotEmpty) {
            _entries = store.entries;
          }
          final visible = _entries.where((file) {
            final categoryMatches = _filter == 'All' || _category(file) == _filter;
            return categoryMatches &&
                (!_favoritesOnly || file.favorite) &&
                file.name.toLowerCase().contains(_query.toLowerCase());
          }).toList();

          return Scaffold(
            appBar: AppBar(
              title: const Text('Library'),
              actions: [
                IconButton(onPressed: _managePlaylists, tooltip: 'Music playlists', icon: const Icon(Icons.queue_music)),
                IconButton(onPressed: _scanDevice, tooltip: 'Scan device media', icon: const Icon(Icons.perm_media_outlined)),
                IconButton(onPressed: _scanFolder, tooltip: 'Scan selected folder', icon: const Icon(Icons.folder_open)),
                IconButton(
                  onPressed: _import,
                  tooltip: 'Import media',
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: _import,
              icon: const Icon(Icons.folder_open),
              label: const Text('Import files'),
            ),
            body: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: TextField(
                    onChanged: (value) => setState(() => _query = value),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Search your library',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      for (final category in [
                        'All',
                        'Videos',
                        'Music',
                        'Images',
                        'Documents',
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(category),
                            selected: _filter == category,
                            onSelected: (_) =>
                                setState(() => _filter = category),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: FilterChip(
                    avatar: const Icon(Icons.favorite, size: 16),
                    label: const Text('Favorites'),
                    selected: _favoritesOnly,
                    onSelected: (value) => setState(() => _favoritesOnly = value),
                  ),
                ),
                Expanded(
                  child: visible.isEmpty
                      ? _emptyState(
                          _entries.isEmpty
                              ? 'Your library is empty'
                              : 'No matching files',
                          'Import files you own from your device. Your library list is saved on this device.',
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
                          itemCount: visible.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 4),
                          itemBuilder: (context, index) {
                            final file = visible[index];
                            final category = _category(file);
                            final playable = category == 'Videos' ||
                                category == 'Music';
                            return Card(
                              child: ListTile(
                                leading: Icon(
                                  category == 'Videos'
                                      ? Icons.movie
                                      : category == 'Music'
                                          ? Icons.music_note
                                          : category == 'Images'
                                              ? Icons.image
                                              : Icons.description,
                                  color: const Color(0xFF8B5CF6),
                                ),
                                title: Text(
                                  file.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  '$category • ${_formatSize(file.size)}',
                                ),
                                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                  IconButton(
                                    tooltip: file.favorite ? 'Remove favorite' : 'Add favorite',
                                    onPressed: () => _toggleFavorite(file),
                                    icon: Icon(file.favorite ? Icons.favorite : Icons.favorite_border, color: file.favorite ? Colors.pinkAccent : null),
                                  ),
                                  PopupMenuButton<String>(
                                  onSelected: (action) {
                                    if (action == 'remove') _remove(file);
                                    if (action == 'playlist') _addToPlaylist(file);
                                    if (action == 'info') {
                                      showDialog<void>(
                                        context: context,
                                        builder: (context) => AlertDialog(
                                          title: Text(file.name),
                                          content: SelectableText(
                                            'Location: ${file.path}\nSize: ${_formatSize(file.size)}\nAdded: ${file.addedAt}',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(context),
                                              child: const Text('Close'),
                                            ),
                                          ],
                                        ),
                                      );
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(
                                      value: 'info',
                                      child: Text('File information'),
                                    ),
                                    if (category == 'Music') PopupMenuItem(value: 'playlist', child: Text('Add to playlist')),
                                    PopupMenuItem(
                                      value: 'remove',
                                      child: Text('Remove from library'),
                                    ),
                                  ],
                                  ),
                                ]),
                                onTap: playable
                                    ? () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => MediaPlayerScreen(
                                              path: file.path,
                                              title: file.name,
                                              forceAudio: category == 'Music',
                                              forceVideo: category == 'Videos',
                                            ),
                                          ),
                                        )
                                    : () => ScaffoldMessenger.of(context)
                                        .showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Preview is available for audio and video files.',
                                            ),
                                          ),
                                        ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      );

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _emptyState(String title, String detail) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.video_library_outlined, size: 54),
              const SizedBox(height: 12),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(detail, textAlign: TextAlign.center),
            ],
          ),
        ),
      );

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
