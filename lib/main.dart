import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'screens/downloads_screen.dart';
import 'screens/library_screen.dart';
import 'services/browser_store.dart';

const _brand = Color(0xFF8B5CF6);
const _background = Color(0xFF090A13);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  runApp(NovaPlayerApp(preferences: preferences));
}

class NovaPlayerApp extends StatefulWidget {
  const NovaPlayerApp({super.key, required this.preferences, this.enableBrowser = true});
  final SharedPreferences preferences;
  final bool enableBrowser;

  @override
  State<NovaPlayerApp> createState() => _NovaPlayerAppState();
}

class _NovaPlayerAppState extends State<NovaPlayerApp> {
  late bool _dark = widget.preferences.getBool('dark_theme') ?? true;

  Future<void> _setTheme(bool value) async {
    setState(() => _dark = value);
    await widget.preferences.setBool('dark_theme', value);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NovaPlayer',
      debugShowCheckedModeBanner: false,
      themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: _brand),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: _background,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _brand,
          brightness: Brightness.dark,
          surface: const Color(0xFF151629),
        ),
        useMaterial3: true,
      ),
      home: NovaShell(isDark: _dark, onThemeChanged: _setTheme, enableBrowser: widget.enableBrowser),
    );
  }
}

class NovaShell extends StatefulWidget {
  const NovaShell({super.key, required this.isDark, required this.onThemeChanged, required this.enableBrowser});
  final bool isDark;
  final ValueChanged<bool> onThemeChanged;
  final bool enableBrowser;

  @override
  State<NovaShell> createState() => _NovaShellState();
}

class _NovaShellState extends State<NovaShell> {
  int _selected = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      widget.enableBrowser ? const BrowserScreen() : const Center(child: Text('Browser test placeholder')),
      const DownloadsPage(),
      const LibraryPage(),
      SettingsScreen(isDark: widget.isDark, onThemeChanged: widget.onThemeChanged),
    ];
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: _selected, children: pages)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selected,
        onDestinationSelected: (index) => setState(() => _selected = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.language_rounded), label: 'Browser'),
          NavigationDestination(icon: Icon(Icons.download_rounded), label: 'Downloads'),
          NavigationDestination(icon: Icon(Icons.video_library_rounded), label: 'Library'),
          NavigationDestination(icon: Icon(Icons.settings_rounded), label: 'Settings'),
        ],
      ),
    );
  }
}

class AppHeader extends StatelessWidget {
  const AppHeader(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
        child: Row(children: [
          const Icon(Icons.play_circle_fill_rounded, color: _brand, size: 30),
          const SizedBox(width: 10),
          Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        ]),
      );
}

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key});

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final _address = TextEditingController();
  late final WebViewController _web;
  bool _started = false;
  bool _loading = false;
  BrowserStore? _store;
  List<String> _history = const [];
  List<String> _bookmarks = const [];
  int _progress = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadBrowserStore();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(_background)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (value) => setState(() => _progress = value),
        onPageStarted: (url) => setState(() {
          _loading = true;
          _error = null;
          _address.text = url;
        }),
        onPageFinished: (url) {
          _store?.addVisit(url).then((_) {
            if (mounted) setState(() => _history = _store!.history);
          });
          if (mounted) setState(() {
            _loading = false;
            _progress = 100;
            _address.text = url;
          });
        },
        onWebResourceError: (error) => setState(() {
          if (error.isForMainFrame ?? false) {
            _loading = false;
            _error = error.description;
          }
        }),
      ));
  }

  Future<void> _loadBrowserStore() async {
    final store = await BrowserStore.create();
    if (!mounted) return;
    setState(() {
      _store = store;
      _history = store.history;
      _bookmarks = store.bookmarks;
    });
  }

  Future<void> _toggleBookmark() async {
    final url = _address.text.trim();
    if (_store == null || url.isEmpty) return;
    await _store!.toggleBookmark(url);
    if (mounted) setState(() => _bookmarks = _store!.bookmarks);
    _showMessage(_bookmarks.contains(url) ? 'Bookmark saved.' : 'Bookmark removed.');
  }

  Future<void> _showBrowserList(String title, List<String> entries) async {
    await showModalBottomSheet<void>(context: context, builder: (sheetContext) => SafeArea(child: SizedBox(
      height: 420,
      child: Column(children: [
        ListTile(title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)), trailing: title == 'History' ? TextButton(onPressed: () async { await _store?.clearHistory(); if (mounted) setState(() => _history = const []); if (sheetContext.mounted) Navigator.pop(sheetContext); }, child: const Text('Clear')) : null),
        Expanded(child: entries.isEmpty ? const Center(child: Text('Nothing here yet')) : ListView.builder(itemCount: entries.length, itemBuilder: (_, index) => ListTile(leading: const Icon(Icons.language), title: Text(entries[index], maxLines: 1, overflow: TextOverflow.ellipsis), onTap: () { Navigator.pop(sheetContext); _navigate(entries[index]); }))),
      ]),
    )));
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _navigate(String raw) async {
    final value = raw.trim();
    if (value.isEmpty) return;
    Uri? uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme) {
      final looksLikeDomain = value.contains('.') && !value.contains(' ');
      uri = Uri.parse(looksLikeDomain
          ? 'https://$value'
          : 'https://www.google.com/search?q=${Uri.encodeQueryComponent(value)}');
    }
    if (!{'http', 'https'}.contains(uri.scheme) || !uri.hasAuthority) {
      _showMessage('Only valid HTTP and HTTPS addresses are supported.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _started = true;
      _loading = true;
      _error = null;
    });
    await _web.loadRequest(uri);
  }

  Future<void> _back() async {
    if (await _web.canGoBack()) {
      await _web.goBack();
    } else {
      setState(() => _started = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (!_started) {
      return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        const AppHeader('NovaPlayer'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: TextField(
            controller: _address,
            onSubmitted: _navigate,
            textInputAction: TextInputAction.go,
            decoration: InputDecoration(
              hintText: 'Search or enter website address',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                icon: const Icon(Icons.arrow_forward_rounded),
                onPressed: () => _navigate(_address.text),
              ),
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
            ),
          ),
        ),
        if (_history.isNotEmpty || _bookmarks.isNotEmpty)
          Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 0), child: Row(children: [
            if (_history.isNotEmpty) Expanded(child: OutlinedButton.icon(onPressed: () => _showBrowserList('History', _history), icon: const Icon(Icons.history), label: const Text('History'))),
            if (_history.isNotEmpty && _bookmarks.isNotEmpty) const SizedBox(width: 8),
            if (_bookmarks.isNotEmpty) Expanded(child: OutlinedButton.icon(onPressed: () => _showBrowserList('Bookmarks', _bookmarks), icon: const Icon(Icons.bookmark_outline), label: const Text('Bookmarks'))),
          ])),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(children: [
            _Shortcut('Google', Icons.search, () => _navigate('https://www.google.com')),
            _Shortcut('YouTube', Icons.smart_display, () => _navigate('https://m.youtube.com')),
            _Shortcut('Wikipedia', Icons.menu_book, () => _navigate('https://www.wikipedia.org')),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 12),
          child: Text('Discover', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(colors: [Color(0xFF5525B8), Color(0xFF172D67)]),
            ),
            child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.auto_awesome, color: Colors.white),
              SizedBox(height: 12),
              Text('Your media, all in one place', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.bold)),
              SizedBox(height: 6),
              Text('Browse the web, save permitted files and enjoy your offline library.', style: TextStyle(color: Colors.white70)),
            ]),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Text('Downloads are limited to sources that explicitly permit saving. DRM and platform restrictions are respected.'),
        ),
      ]);
    }

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
        child: Row(children: [
          IconButton(tooltip: 'Back', onPressed: _back, icon: const Icon(Icons.arrow_back)),
          IconButton(tooltip: 'Forward', onPressed: () => _web.goForward(), icon: const Icon(Icons.arrow_forward)),
          Expanded(
            child: TextField(
              controller: _address,
              onSubmitted: _navigate,
              textInputAction: TextInputAction.go,
              decoration: InputDecoration(
                hintText: 'Website address',
                isDense: true,
                filled: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
          ),
          IconButton(tooltip: 'Bookmark', onPressed: _toggleBookmark, icon: Icon(_bookmarks.contains(_address.text) ? Icons.bookmark : Icons.bookmark_add_outlined)),
          IconButton(tooltip: 'Reload', onPressed: () => _web.reload(), icon: const Icon(Icons.refresh)),
          IconButton(tooltip: 'Close page', onPressed: () => setState(() => _started = false), icon: const Icon(Icons.close)),
        ]),
      ),
      if (_loading) LinearProgressIndicator(value: _progress == 0 ? null : _progress / 100),
      Expanded(
        child: _error == null
            ? WebViewWidget(controller: _web)
            : Center(child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.wifi_off_rounded, size: 48, color: _brand),
                  const SizedBox(height: 12),
                  const Text('This page could not be loaded.', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: () => _navigate(_address.text), child: const Text('Try again')),
                ]),
              )),
      ),
    ]);
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut(this.label, this.icon, this.onTap);
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Column(children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(17),
              ),
              child: Icon(icon, color: _brand),
            ),
            const SizedBox(height: 7),
            Text(label, style: Theme.of(context).textTheme.labelSmall),
          ]),
        ),
      );
}

class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context) => ListView(children: [
        const AppHeader('Downloads'),
        const _EmptyState(
          icon: Icons.download_for_offline_outlined,
          title: 'No downloads yet',
          message: 'The download queue and file transfer engine are not connected in this build.',
        ),
      ]);
}

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) => ListView(children: [
        const AppHeader('Library'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.05,
            children: const [
              _MediaTile(Icons.perm_media, 'All Media'),
              _MediaTile(Icons.movie, 'Videos'),
              _MediaTile(Icons.music_note, 'Music'),
              _MediaTile(Icons.image, 'Images'),
              _MediaTile(Icons.description, 'Documents'),
              _MediaTile(Icons.queue_music, 'Playlists'),
            ],
          ),
        ),
        const _EmptyState(
          icon: Icons.video_library_outlined,
          title: 'Your library is waiting',
          message: 'Local media indexing and playback are not connected in this build.',
        ),
      ]);
}

class _MediaTile extends StatelessWidget {
  const _MediaTile(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Card(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: _brand, size: 28),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.isDark, required this.onThemeChanged});
  final bool isDark;
  final ValueChanged<bool> onThemeChanged;

  @override
  Widget build(BuildContext context) => ListView(children: [
        const AppHeader('Settings'),
        Card(
          child: SwitchListTile(
            value: isDark,
            onChanged: onThemeChanged,
            secondary: const Icon(Icons.dark_mode_outlined, color: _brand),
            title: const Text('Dark theme'),
            subtitle: const Text('Your preference is saved on this device'),
          ),
        ),
        const _SettingRow(Icons.language, 'Browser', 'Search engine, homepage and privacy'),
        const _SettingRow(Icons.download, 'Downloads', 'Location, notifications and queue'),
        const _SettingRow(Icons.headphones, 'Player', 'Playback, subtitles and audio'),
        const _SettingRow(Icons.shield_outlined, 'Privacy & security', 'Permissions and browsing data'),
        const _SettingRow(Icons.info_outline, 'About NovaPlayer', 'Version 0.2.0 • Development'),
      ]);
}

class _SettingRow extends StatelessWidget {
  const _SettingRow(this.icon, this.title, this.subtitle);
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
        child: ListTile(
          leading: Icon(icon, color: _brand),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
        ),
      );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, required this.message});
  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(30, 44, 30, 30),
        child: Column(children: [
          Icon(icon, size: 58, color: _brand),
          const SizedBox(height: 14),
          Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 7),
          Text(message, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
        ]),
      );
}
