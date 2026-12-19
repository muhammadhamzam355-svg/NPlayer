import 'package:flutter/material.dart';

void main() => runApp(const NovaPlayerApp());

const brand = Color(0xFF8B5CF6);

class NovaPlayerApp extends StatefulWidget {
  const NovaPlayerApp({super.key});
  @override
  State<NovaPlayerApp> createState() => _NovaPlayerAppState();
}

class _NovaPlayerAppState extends State<NovaPlayerApp> {
  ThemeMode mode = ThemeMode.dark;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'NovaPlayer',
    debugShowCheckedModeBanner: false,
    themeMode: mode,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: brand), useMaterial3: true),
    darkTheme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF090A13),
      colorScheme: ColorScheme.fromSeed(seedColor: brand, brightness: Brightness.dark, surface: const Color(0xFF151629)),
      useMaterial3: true,
    ),
    home: NovaShell(
      isDark: mode == ThemeMode.dark,
      onThemeChanged: (dark) => setState(() => mode = dark ? ThemeMode.dark : ThemeMode.light),
    ),
  );
}

class NovaShell extends StatefulWidget {
  const NovaShell({super.key, required this.isDark, required this.onThemeChanged});
  final bool isDark;
  final ValueChanged<bool> onThemeChanged;
  @override
  State<NovaShell> createState() => _NovaShellState();
}

class _NovaShellState extends State<NovaShell> {
  int selected = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const BrowserScreen(),
      const DownloadsScreen(),
      const LibraryScreen(),
      SettingsScreen(isDark: widget.isDark, onThemeChanged: widget.onThemeChanged),
    ];
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: selected, children: pages)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected,
        onDestinationSelected: (index) => setState(() => selected = index),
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

class Header extends StatelessWidget {
  const Header(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
    child: Row(children: [
      const Icon(Icons.play_circle_fill_rounded, color: brand, size: 30),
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
  final address = TextEditingController();
  bool showFormats = false;

  @override
  void dispose() {
    address.dispose();
    super.dispose();
  }

  void open(String value) {
    final uri = Uri.tryParse(value.contains('://') ? value : 'https://$value');
    if (uri == null || !uri.hasAuthority) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid website address.')));
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => BrowserPlaceholder(url: uri.toString())));
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.only(bottom: 24), children: [
    const Header('NovaPlayer'),
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: TextField(
        controller: address,
        onSubmitted: open,
        decoration: InputDecoration(
          hintText: 'Search or enter website address',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward_rounded), onPressed: () => open(address.text)),
          filled: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
        ),
      ),
    ),
    const SizedBox(height: 18),
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(children: [
        _site('Google', Icons.search, () => open('https://www.google.com')),
        _site('YouTube', Icons.smart_display, () => open('https://m.youtube.com')),
        _site('Wikipedia', Icons.menu_book, () => open('https://www.wikipedia.org')),
        _site('Bookmarks', Icons.bookmark_outline, () => _message('Bookmarks will be added with browser storage.')),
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
    ListTile(
      title: const Text('Download format selector preview'),
      subtitle: const Text('Options are enabled only when an authorized source supplies them.'),
      trailing: IconButton(icon: Icon(showFormats ? Icons.expand_less : Icons.expand_more), onPressed: () => setState(() => showFormats = !showFormats)),
    ),
    if (showFormats)
      Card(
        margin: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(children: [
          for (final format in ['MP4 • 1080p', 'MP4 • 720p', 'MP4 • 480p', 'MP3 • 128 kbps', 'MP3 • 320 kbps'])
            ListTile(
              dense: true,
              leading: const Icon(Icons.file_download_outlined, color: brand),
              title: Text(format),
              trailing: const Text('Preview'),
              onTap: () => _message('Connect an authorized media provider to populate real format choices.'),
            ),
        ]),
      ),
    const Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Text('NovaPlayer will not bypass DRM, sign-in, paywalls or platform restrictions.'),
    ),
  ]);

  Widget _site(String label, IconData icon, VoidCallback action) => Expanded(
    child: InkWell(
      onTap: action,
      borderRadius: BorderRadius.circular(16),
      child: Column(children: [
        Container(
          width: 52, height: 52,
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(17)),
          child: Icon(icon, color: brand),
        ),
        const SizedBox(height: 7),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ]),
    ),
  );

  void _message(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

class BrowserPlaceholder extends StatelessWidget {
  const BrowserPlaceholder({super.key, required this.url});
  final String url;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(url, maxLines: 1, overflow: TextOverflow.ellipsis)),
    body: Center(child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.public, color: brand, size: 56),
        const SizedBox(height: 14),
        const Text('Browser engine integration is the next milestone.', textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(url, textAlign: TextAlign.center),
        const SizedBox(height: 18),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
      ]),
    )),
  );
}

class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});
  @override
  Widget build(BuildContext context) => ListView(children: [
    const Header('Downloads'),
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(children: [
        _metric(context, 'Active', '0'),
        _metric(context, 'Completed', '0'),
        _metric(context, 'Failed', '0'),
      ]),
    ),
    const Empty(icon: Icons.download_for_offline_outlined, title: 'No downloads yet', message: 'Authorized downloads will appear here with progress, pause and resume controls.'),
  ]);
}

Widget _metric(BuildContext context, String label, String value) => Expanded(
  child: Card(child: Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Column(children: [
      Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: brand, fontWeight: FontWeight.bold)),
      Text(label),
    ]),
  )),
);

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});
  @override
  Widget build(BuildContext context) => ListView(children: [
    const Header('Library'),
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: GridView.count(
        crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.05,
        children: const [
          MediaTile(Icons.perm_media, 'All Media'), MediaTile(Icons.movie, 'Videos'),
          MediaTile(Icons.music_note, 'Music'), MediaTile(Icons.image, 'Images'),
          MediaTile(Icons.description, 'Documents'), MediaTile(Icons.queue_music, 'Playlists'),
        ],
      ),
    ),
    const Empty(icon: Icons.video_library_outlined, title: 'Your library is waiting', message: 'Local media indexing and playback will appear here after the media layer is connected.'),
  ]);
}

class MediaTile extends StatelessWidget {
  const MediaTile(this.icon, this.label, {super.key});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Card(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
    Icon(icon, color: brand, size: 28),
    const SizedBox(height: 8),
    Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
  ]));
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.isDark, required this.onThemeChanged});
  final bool isDark;
  final ValueChanged<bool> onThemeChanged;
  @override
  Widget build(BuildContext context) => ListView(children: [
    const Header('Settings'),
    Card(child: SwitchListTile(
      value: isDark, onChanged: onThemeChanged,
      secondary: const Icon(Icons.dark_mode_outlined, color: brand),
      title: const Text('Dark theme'), subtitle: const Text('Switch appearance'),
    )),
    const SettingRow(Icons.language, 'Browser', 'Search engine, homepage and privacy'),
    const SettingRow(Icons.download, 'Downloads', 'Location, notifications and queue'),
    const SettingRow(Icons.headphones, 'Player', 'Playback, subtitles and audio'),
    const SettingRow(Icons.shield_outlined, 'Privacy & security', 'Permissions and browsing data'),
    const SettingRow(Icons.info_outline, 'About NovaPlayer', 'Version 0.1.0 • Development'),
  ]);
}

class SettingRow extends StatelessWidget {
  const SettingRow(this.icon, this.title, this.subtitle, {super.key});
  final IconData icon;
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
    child: ListTile(leading: Icon(icon, color: brand), title: Text(title), subtitle: Text(subtitle), trailing: const Icon(Icons.chevron_right)),
  );
}

class Empty extends StatelessWidget {
  const Empty({super.key, required this.icon, required this.title, required this.message});
  final IconData icon;
  final String title;
  final String message;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(30, 44, 30, 30),
    child: Column(children: [
      Icon(icon, size: 58, color: brand),
      const SizedBox(height: 14),
      Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
      const SizedBox(height: 7),
      Text(message, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
    ]),
  );
}
