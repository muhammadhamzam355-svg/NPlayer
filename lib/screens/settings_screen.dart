import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/browser_store.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.isDark,
    required this.onThemeChanged,
  });

  final bool isDark;
  final ValueChanged<bool> onThemeChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _confirmDownloads = true;
  bool _clearOnExit = false;
  String _searchEngine = 'Google';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _confirmDownloads = preferences.getBool('confirm_downloads') ?? true;
      _clearOnExit = preferences.getBool('clear_browser_on_exit') ?? false;
      _searchEngine = preferences.getString('search_engine') ?? 'Google';
      _loading = false;
    });
  }

  Future<void> _saveBool(String key, bool value) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(key, value);
  }

  Future<void> _chooseSearchEngine() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final engine in ['Google', 'Bing', 'DuckDuckGo'])
              ListTile(
                title: Text(engine),
                trailing: engine == _searchEngine ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, engine),
              ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('search_engine', selected);
    if (mounted) setState(() => _searchEngine = selected);
  }

  Future<void> _clearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear browsing history?'),
        content: const Text('This removes saved browser history from this device. Bookmarks will remain.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Clear history')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final store = await BrowserStore.create();
    await store.clearHistory();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Browsing history cleared.')),
      );
    }
  }

  Future<void> _clearBookmarks() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear bookmarks?'),
        content: const Text('All saved browser bookmarks will be removed from this device.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Clear bookmarks')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final store = await BrowserStore.create();
    await store.clearBookmarks();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bookmarks cleared.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Text('Settings', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 16),
        _section(context, 'Appearance', [
          SwitchListTile(
            value: widget.isDark,
            onChanged: widget.onThemeChanged,
            secondary: const Icon(Icons.dark_mode_outlined),
            title: const Text('Dark theme'),
            subtitle: const Text('Use the dark colour scheme'),
          ),
        ]),
        _section(context, 'Browser', [
          ListTile(
            leading: const Icon(Icons.search),
            title: const Text('Search engine'),
            subtitle: Text(_searchEngine),
            trailing: const Icon(Icons.chevron_right),
            onTap: _chooseSearchEngine,
          ),
          SwitchListTile(
            value: _clearOnExit,
            onChanged: (value) {
              setState(() => _clearOnExit = value);
              _saveBool('clear_browser_on_exit', value);
            },
            secondary: const Icon(Icons.cleaning_services_outlined),
            title: const Text('Clear history when app is closed'),
            subtitle: const Text('Clears saved browsing history when the app moves to the background'),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Clear browsing history'),
            onTap: _clearHistory,
          ),
          ListTile(
            leading: const Icon(Icons.bookmark_remove_outlined),
            title: const Text('Clear bookmarks'),
            onTap: _clearBookmarks,
          ),
        ]),
        _section(context, 'Downloads', [
          SwitchListTile(
            value: _confirmDownloads,
            onChanged: (value) {
              setState(() => _confirmDownloads = value);
              _saveBool('confirm_downloads', value);
            },
            secondary: const Icon(Icons.download_outlined),
            title: const Text('Confirm before downloading'),
            subtitle: const Text('Ask before adding a direct file URL to the queue'),
          ),
          const ListTile(
            leading: Icon(Icons.verified_user_outlined),
            title: Text('Authorized downloads only'),
            subtitle: Text('No DRM, sign-in, paywall or platform restriction bypass.'),
          ),
        ]),
        _section(context, 'About', const [
          ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('NovaPlayer'),
            subtitle: Text('Version 0.4.0 • Android development build'),
          ),
        ]),
      ],
    );
  }

  Widget _section(BuildContext context, String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            ListTile(
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}
