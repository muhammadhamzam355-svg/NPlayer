import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'screens/downloads_screen.dart';
import 'screens/library_screen.dart';
import 'screens/settings_screen.dart';
import 'services/browser_store.dart';
import 'services/download_manager.dart';
import 'services/direct_video_policy.dart';
import 'services/ytdlp_task_store.dart';

const _brand = Color(0xFF8B5CF6);
const _background = Color(0xFF090A13);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  try {
    await YtDlpTaskStore.recoverInterruptedTasks();
  } catch (_) {
    // A damaged optional history must not prevent the app from starting.
  }
  runApp(NovaPlayerApp(preferences: preferences));
}

class NovaPlayerApp extends StatefulWidget {
  const NovaPlayerApp({super.key, required this.preferences, this.enableBrowser = true});
  final SharedPreferences preferences;
  final bool enableBrowser;

  @override
  State<NovaPlayerApp> createState() => _NovaPlayerAppState();
}

class _NovaPlayerAppState extends State<NovaPlayerApp> with WidgetsBindingObserver {
  late bool _dark = widget.preferences.getBool('dark_theme') ?? true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      unawaited(_clearHistoryIfConfigured());
    }
  }

  Future<void> _clearHistoryIfConfigured() async {
    if (!(widget.preferences.getBool('clear_browser_on_exit') ?? false)) return;
    try {
      final store = await BrowserStore.create();
      await store.clearHistory();
    } catch (_) {
      // Privacy cleanup must never interrupt app lifecycle handling.
    }
  }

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
  DownloadManager? _downloadManager;

  @override
  void initState() {
    super.initState();
    _loadBrowserStore();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(_background)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (value) { if (mounted) setState(() => _progress = value); },
        onPageStarted: (url) { if (!mounted) return; setState(() {
          _loading = true;
          _error = null;
          _address.text = url;
        }); },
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
        onWebResourceError: (error) { if (!mounted) return; setState(() {
          if (error.isForMainFrame ?? false) {
            _loading = false;
            _error = error.description;
          }
        }); },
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
    _downloadManager?.dispose();
    super.dispose();
  }

  Future<void> _detectAndDownloadVideo() async {
    try {
      final raw = await _web.runJavaScriptReturningResult(r'''JSON.stringify((() => {
        const allowed = /\.(mp4|m4v|mov|webm|ogv)(?:$|[?#])/i;
        const found = new Map();
        const add = (url, label) => {
          if (!url || !/^https?:\/\//i.test(url) || !allowed.test(url)) return;
          found.set(url, {url, label: label || document.title || 'Video'});
        };
        document.querySelectorAll('video').forEach((video, index) => {
          add(video.currentSrc || video.src, video.getAttribute('aria-label') || `Video ${index + 1}`);
          video.querySelectorAll('source[src]').forEach(source => add(source.src, `Video ${index + 1}`));
        });
        document.querySelectorAll('video source[src]').forEach((source, index) => add(source.src, `Video source ${index + 1}`));
        document.querySelectorAll('a[href]').forEach((anchor, index) => add(anchor.href, anchor.textContent.trim() || `Video link ${index + 1}`));
        return Array.from(found.values());
      })())''');
      dynamic decoded = raw;
      if (decoded is String) {
        decoded = jsonDecode(decoded);
        if (decoded is String) decoded = jsonDecode(decoded);
      }
      if (decoded is! List) throw const FormatException('Unexpected media list response.');
      final candidates = decoded.whereType<Map>().map((item) => {
        'url': item['url']?.toString() ?? '',
        'label': item['label']?.toString() ?? 'Video',
      }).where((item) => DirectVideoPolicy.isSupportedDirectVideoUrl(item['url']!)).toList();
      if (!mounted) return;
      if (candidates.isEmpty) {
        _showMessage('No direct video file was detected on this page. Protected streams and embedded manifests are not supported.');
        return;
      }
      final selected = await showModalBottomSheet<Map<String, String>>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) {
          bool authorized = false;
          String? selectedUrl;
          return StatefulBuilder(builder: (context, setSheetState) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Videos found on this page', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text('Only direct video files are listed. DRM, HLS/DASH manifests, login-only and restricted streams are not extracted.'),
                const SizedBox(height: 8),
                ...candidates.map((candidate) => RadioListTile<String>(
                  value: candidate['url']!,
                  groupValue: selectedUrl,
                  onChanged: (value) => setSheetState(() => selectedUrl = value),
                  title: Text(candidate['label']!, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(candidate['url']!, maxLines: 2, overflow: TextOverflow.ellipsis),
                )),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: authorized,
                  onChanged: (value) => setSheetState(() => authorized = value ?? false),
                  title: const Text('I own this video or the website explicitly permits downloading it.'),
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                SizedBox(width: double.infinity, child: FilledButton(
                  onPressed: authorized && selectedUrl != null ? () {
                    final chosen = candidates.firstWhere((item) => item['url'] == selectedUrl);
                    Navigator.pop(sheetContext, chosen);
                  } : null,
                  child: const Text('Add to Downloads'),
                )),
              ]),
            ),
          ));
        },
      );
      if (selected == null || !mounted) return;
      final manager = _downloadManager ??= await DownloadManager.create();
      await manager.enqueue(
        url: selected['url']!,
        fileName: null,
        sourceAllowsDownload: true,
      );
      if (mounted) _showMessage('Authorized video added to Downloads.');
    } catch (error) {
      if (mounted) _showMessage('Could not detect a downloadable video: $error');
    }
  }

  Future<void> _navigate(String raw) async {
    final value = raw.trim();
    if (value.isEmpty) return;
    Uri? uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme) {
      final looksLikeDomain = value.contains('.') && !value.contains(' ');
      if (looksLikeDomain) {
        uri = Uri.parse('https://$value');
      } else {
        final preferences = await SharedPreferences.getInstance();
        final engine = preferences.getString('search_engine') ?? 'Google';
        final query = Uri.encodeQueryComponent(value);
        final searchUrl = switch (engine) {
          'Bing' => 'https://www.bing.com/search?q=$query',
          'DuckDuckGo' => 'https://duckduckgo.com/?q=$query',
          _ => 'https://www.google.com/search?q=$query',
        };
        uri = Uri.parse(searchUrl);
      }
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
          IconButton(tooltip: 'Find permitted video files', onPressed: _detectAndDownloadVideo, icon: const Icon(Icons.download_for_offline_outlined)),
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

