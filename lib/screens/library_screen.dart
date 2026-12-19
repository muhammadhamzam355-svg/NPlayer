import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'media_player_screen.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final List<PlatformFile> _files = [];
  String _filter = 'All';
  String _query = '';

  static const _video = {'mp4', 'm4v', 'mov', 'webm', 'mkv', '3gp'};
  static const _audio = {'mp3', 'm4a', 'aac', 'wav', 'ogg', 'flac', 'opus'};
  static const _images = {'jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'};
  static const _docs = {'pdf', 'txt', 'doc', 'docx', 'ppt', 'pptx', 'xls', 'xlsx'};

  Future<void> _import() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: [..._video, ..._audio, ..._images, ..._docs],
        withData: false,
      );
      if (result == null || !mounted) return;
      setState(() {
        for (final file in result.files) {
          if (file.path != null && _files.every((existing) => existing.path != file.path)) {
            _files.add(file);
          }
        }
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not import files: $error')));
    }
  }

  String _category(PlatformFile file) {
    final ext = file.extension?.toLowerCase() ?? '';
    if (_video.contains(ext)) return 'Videos';
    if (_audio.contains(ext)) return 'Music';
    if (_images.contains(ext)) return 'Images';
    return 'Documents';
  }

  @override
  Widget build(BuildContext context) {
    final visible = _files.where((file) {
      final categoryMatches = _filter == 'All' || _category(file) == _filter;
      return categoryMatches && file.name.toLowerCase().contains(_query.toLowerCase());
    }).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Library'), actions: [
        IconButton(onPressed: _import, tooltip: 'Import media', icon: const Icon(Icons.add)),
      ]),
      floatingActionButton: FloatingActionButton.extended(onPressed: _import, icon: const Icon(Icons.folder_open), label: const Text('Import files')),
      body: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 10), child: TextField(
          onChanged: (value) => setState(() => _query = value),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search your imported files', border: OutlineInputBorder()),
        )),
        SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
          for (final category in ['All', 'Videos', 'Music', 'Images', 'Documents'])
            Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(category), selected: _filter == category, onSelected: (_) => setState(() => _filter = category))),
        ])),
        Expanded(child: visible.isEmpty
          ? Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.video_library_outlined, size: 54),
              const SizedBox(height: 12),
              Text(_files.isEmpty ? 'Your library is empty' : 'No matching files', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              const Text('Import files you own from your device. They remain in their original locations.', textAlign: TextAlign.center),
            ])))
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              itemCount: visible.length,
              separatorBuilder: (_, __) => const SizedBox(height: 4),
              itemBuilder: (context, index) {
                final file = visible[index];
                final category = _category(file);
                final playable = _video.contains(file.extension?.toLowerCase()) || _audio.contains(file.extension?.toLowerCase());
                return Card(child: ListTile(
                  leading: Icon(category == 'Videos' ? Icons.movie : category == 'Music' ? Icons.music_note : category == 'Images' ? Icons.image : Icons.description, color: const Color(0xFF8B5CF6)),
                  title: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('$category • ${_formatSize(file.size)}'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (action) {
                      if (action == 'remove') setState(() => _files.removeWhere((item) => item.path == file.path));
                    },
                    itemBuilder: (_) => const [PopupMenuItem(value: 'remove', child: Text('Remove from library'))],
                  ),
                  onTap: playable && file.path != null
                    ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MediaPlayerScreen(path: file.path!, title: file.name)))
                    : () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Preview is available for audio and video files.'))),
                ));
              },
            )),
      ]),
    );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
