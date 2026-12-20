import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'screens/downloads_screen.dart';
import 'screens/library_screen.dart';
import 'screens/settings_screen.dart';
import 'services/browser_store.dart';
import 'services/background_download_runtime.dart';
import 'services/download_manager.dart';
import 'services/direct_video_policy.dart';
import 'services/ytdlp_task_store.dart';
import 'services/nplayer_audio_handler.dart';

const _brand = Color(0xFF8B5CF6);
const _background = Color(0xFF090A13);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  await NPlayerAudioHandler.initialize();
  try {
    await BackgroundDownloadRuntime.initialize();
  } catch (_) {
    // The app can still start if the optional background engine is unavailable.
  }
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
  final List<Widget?> _pages = List<Widget?>.filled(4, null);

  @override
  void initState() {
    super.initState();
    _pages[0] = _createPage(0);
  }

  Widget _createPage(int index) {
    switch (index) {
      case 0:
        return widget.enableBrowser
            ? const BrowserScreen()
            : const Center(child: Text('Browser test placeholder'));
      case 1:
        return const DownloadsPage();
      case 2:
        return const LibraryPage();
      case 3:
        return SettingsScreen(
          isDark: widget.isDark,
          onThemeChanged: widget.onThemeChanged,
        );
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = List<Widget>.generate(
      _pages.length,
      (index) => _pages[index] ?? const SizedBox.shrink(),
    );
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(index: _selected, children: children),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selected,
        onDestinationSelected: (index) {
          setState(() {
            _selected = index;
            _pages[index] ??= _createPage(index);
          });
        },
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

class _BrowserTab {
  _BrowserTab({required this.private});
  final bool private;
  late WebViewController controller;
  final address = TextEditingController();
  String url = '';
  String? error;
  bool loading = false;
  int progress = 0;
  void dispose() => address.dispose();
}

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key});
  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final List<_BrowserTab> _tabs = [];
  BrowserStore? _store;
  DownloadManager? _downloadManager;
  List<String> _history = const [];
  List<String> _bookmarks = const [];
  int _active = 0;
  bool _desktop = false;
  _BrowserTab get _tab => _tabs[_active];
  WebViewController get _web => _tab.controller;

  @override
  void initState() { super.initState(); _loadStore(); _newTab(); }

  Future<void> _loadStore() async {
    final store = await BrowserStore.create();
    if (!mounted) return;
    setState(() { _store=store; _history=store.history; _bookmarks=store.bookmarks; });
  }

  WebViewController _makeController(_BrowserTab tab) => WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setBackgroundColor(_background)
    ..setNavigationDelegate(NavigationDelegate(
      onProgress:(v){if(mounted&&_tabs.contains(tab))setState(()=>tab.progress=v);},
      onPageStarted:(url){if(mounted&&_tabs.contains(tab))setState(() { tab.url=url; tab.address.text=url; tab.loading=true; tab.error=null; });},
      onPageFinished:(url) async {
        if(!mounted||!_tabs.contains(tab))return;
        tab.url=url;tab.address.text=url;tab.loading=false;tab.progress=100;
        if(!tab.private&&_store!=null){await _store!.addVisit(url);if(mounted)setState(()=>_history=_store!.history);}
        if(mounted)setState(() {});
      },
      onWebResourceError:(e){if(mounted&&_tabs.contains(tab)&&(e.isForMainFrame??false))setState(() { tab.error=e.description; tab.loading=false; });},
    ));

  void _newTab({bool private=false,String? url}) {
    final tab=_BrowserTab(private:private);
    tab.controller=_makeController(tab);
    _tabs.add(tab);_active=_tabs.length-1;
    if (_desktop) {
      unawaited(tab.controller.setUserAgent('Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/120.0.0.0 Safari/537.36'));
    }
    if(mounted)setState(() {});
    if(url!=null)_navigate(url);
  }

  Future<void> _closeTab(int index) async {
    if(index<0||index>=_tabs.length)return;
    _tabs.removeAt(index).dispose();
    if(_tabs.isEmpty){_newTab();}
    else { _active=_active>=_tabs.length?_tabs.length-1:(_active>index?_active-1:_active);if(mounted)setState(() {}); }
  }

  Future<void> _showTabs() async {
    await showModalBottomSheet<void>(context:context,isScrollControlled:true,builder:(sheet)=>SafeArea(child:SizedBox(height:430,child:Column(children:[
      ListTile(title:Text('Tabs ('+_tabs.length.toString()+')'),trailing:IconButton(icon:const Icon(Icons.add),onPressed:(){Navigator.pop(sheet);_newTab();})),
      Expanded(child:ListView.builder(itemCount:_tabs.length,itemBuilder:(_,i){final t=_tabs[i];return ListTile(
        leading:Icon(t.private?Icons.visibility_off:Icons.language),
        title:Text(t.url.isEmpty?'New tab':t.url,maxLines:1,overflow:TextOverflow.ellipsis),
        selected:i==_active,
        onTap:(){setState(()=>_active=i);if(_desktop){_tabs[i].controller.setUserAgent('Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/120.0.0.0 Safari/537.36');}Navigator.pop(sheet);},
        trailing:IconButton(icon:const Icon(Icons.close),onPressed:(){Navigator.pop(sheet);_closeTab(i);}),
      );})),
      Padding(padding:const EdgeInsets.all(12),child:Row(children:[
        Expanded(child:OutlinedButton.icon(onPressed:(){Navigator.pop(sheet);_newTab(private:true);},icon:const Icon(Icons.visibility_off),label:const Text('Private tab'))),
        const SizedBox(width:8),
        Expanded(child:FilledButton.icon(onPressed:(){Navigator.pop(sheet);_newTab();},icon:const Icon(Icons.add),label:const Text('New tab'))),
      ])),
    ]))));
  }

  Future<void> _navigate(String raw) async {
    final value=raw.trim();if(value.isEmpty)return;
    Uri? uri=Uri.tryParse(value);
    if(uri==null||!uri.hasScheme){
      if(value.contains('.')&&!value.contains(' ')){uri=Uri.parse('https://'+value);}
      else{
        final prefs=await SharedPreferences.getInstance();final q=Uri.encodeQueryComponent(value);
        final engine=prefs.getString('search_engine')??'Google';
        uri=Uri.parse(switch(engine){'Bing'=>'https://www.bing.com/search?q='+q,'DuckDuckGo'=>'https://duckduckgo.com/?q='+q,_=>'https://www.google.com/search?q='+q});
      }
    }
    if(!{'http','https'}.contains(uri.scheme)||!uri.hasAuthority){_message('Only HTTP and HTTPS addresses are supported.');return;}
    FocusScope.of(context).unfocus();setState(() { _tab.url=uri.toString(); _tab.loading=true; _tab.error=null; });
    await _web.loadRequest(uri);
  }

  Future<void> _bookmark() async {
    if(_tab.private||_store==null||_tab.url.isEmpty)return;
    await _store!.toggleBookmark(_tab.url);
    if(mounted)setState(()=>_bookmarks=_store!.bookmarks);
  }

  Future<void> _setDesktop(bool value) async {
    setState(()=>_desktop=value);
    await _web.setUserAgent(value?'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/120.0.0.0 Safari/537.36':null);
    if(_tab.url.isNotEmpty)await _web.reload();
  }

  Future<void> _findVideos() async {
    try{
      final raw=await _web.runJavaScriptReturningResult(r'''JSON.stringify(Array.from(document.querySelectorAll('video,video source,a[href]')).map(e=>({url:e.currentSrc||e.src||e.href,label:e.getAttribute('aria-label')||e.textContent||document.title||'Video'})).filter(x=>/^https?:\/\//i.test(x.url||'')&&/\.(mp4|m4v|mov|webm|ogv)(?:$|[?#])/i.test(x.url)))''');
      dynamic data=raw;if(data is String){data=jsonDecode(data);if(data is String)data=jsonDecode(data);}
      if(data is! List)throw const FormatException('Invalid media list');
      final candidates=data.whereType<Map>().map((e)=>{'url':e['url']?.toString()??'','label':e['label']?.toString()??'Video'}).where((e)=>DirectVideoPolicy.isSupportedDirectVideoUrl(e['url']!)).toList();
      if(!mounted)return;if(candidates.isEmpty){_message('No direct video file found. Protected streams are not supported.');return;}
      String? selectedUrl;bool allowed=false;
      final chosen=await showModalBottomSheet<Map<String,String>>(context:context,isScrollControlled:true,builder:(sheet)=>StatefulBuilder(builder:(context,setSheet)=>SafeArea(child:Padding(padding:const EdgeInsets.all(16),child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Text('Direct video files'),
        RadioGroup<String>(
          groupValue: selectedUrl,
          onChanged: (value) => setSheet(() => selectedUrl = value),
          child: Column(
            children: candidates
                .map(
                  (entry) => RadioListTile<String>(
                    value: entry['url']!,
                    title: Text(entry['label']!, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(entry['url']!, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
          ),
        ),
        CheckboxListTile(value:allowed,onChanged:(v)=>setSheet(()=>allowed=v??false),title:const Text('I own this media or have permission to download it.')),
        FilledButton(onPressed:allowed&&selectedUrl!=null?()=>Navigator.pop(sheet,candidates.firstWhere((e)=>e['url']==selectedUrl)):null,child:const Text('Add download')),
      ])))));
      if(chosen==null||!mounted)return;
      final manager=_downloadManager??=await DownloadManager.create();
      await manager.enqueue(url:chosen['url']!,sourceAllowsDownload:true);
      if(mounted)_message('Added to Downloads.');
    }catch(e){if(mounted)_message('Could not inspect page: $e');}
  }

  Future<void> _back() async {
    if(await _web.canGoBack()){await _web.goBack();}
    else{setState(() { _tab.url=''; _tab.address.clear(); });}
  }

  Future<void> _showHistory() async {
    final entries=_tab.private?const <String>[]:_history;
    await showModalBottomSheet<void>(context:context,builder:(sheet)=>SafeArea(child:SizedBox(height:400,child:Column(children:[
      ListTile(title:const Text('History'),trailing:TextButton(onPressed:()async{await _store?.clearHistory();if(mounted)setState(()=>_history=[]);if(sheet.mounted)Navigator.pop(sheet);},child:const Text('Clear'))),
      Expanded(child:ListView(children:[for(final item in entries)ListTile(title:Text(item,maxLines:1,overflow:TextOverflow.ellipsis),onTap:(){Navigator.pop(sheet);_navigate(item);})])),
    ]))));
  }

  void _message(String value)=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(value)));
  @override
  void dispose(){for(final t in _tabs){t.dispose();}_downloadManager?.dispose();super.dispose();}

  Widget _home()=>ListView(padding:const EdgeInsets.all(18),children:[
    const AppHeader('NovaPlayer'),
    TextField(controller:_tab.address,onSubmitted:_navigate,textInputAction:TextInputAction.go,decoration:InputDecoration(hintText:'Search or enter website',prefixIcon:const Icon(Icons.search),suffixIcon:IconButton(icon:const Icon(Icons.arrow_forward),onPressed:()=>_navigate(_tab.address.text)),border:OutlineInputBorder(borderRadius:BorderRadius.circular(16)))),
    if(!_tab.private)Wrap(spacing:8,children:[
      OutlinedButton.icon(onPressed:_showHistory,icon:const Icon(Icons.history),label:const Text('History')),
      OutlinedButton.icon(onPressed:()=>_showSaved('Bookmarks',_bookmarks),icon:const Icon(Icons.bookmark),label:const Text('Bookmarks')),
    ]),
    Row(children:[_Shortcut('Google',Icons.search,()=>_navigate('https://google.com')),_Shortcut('YouTube',Icons.smart_display,()=>_navigate('https://m.youtube.com')),_Shortcut('Wikipedia',Icons.menu_book,()=>_navigate('https://wikipedia.org'))]),
    const Text('Browse the web, save permitted files and enjoy your offline library.'),
  ]);

  Future<void> _showSaved(String title,List<String> values) async {
    await showModalBottomSheet<void>(context:context,builder:(sheet)=>SafeArea(child:SizedBox(height:400,child:ListView(children:[
      ListTile(title:Text(title)),
      for(final item in values)ListTile(title:Text(item,maxLines:1,overflow:TextOverflow.ellipsis),onTap:(){Navigator.pop(sheet);_navigate(item);}),
    ]))));
  }

  @override
  Widget build(BuildContext context){
    final page=_tab.url.isNotEmpty;
    return Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(5,5,5,3),child:Row(children:[
        IconButton(tooltip:'Back',onPressed:_back,icon:const Icon(Icons.arrow_back)),
        if(page)IconButton(tooltip:'Forward',onPressed:()=>_web.goForward(),icon:const Icon(Icons.arrow_forward)),
        Expanded(child:TextField(controller:_tab.address,onSubmitted:_navigate,textInputAction:TextInputAction.go,decoration:const InputDecoration(hintText:'Search or website',isDense:true,border:OutlineInputBorder()))),
        if(page)IconButton(tooltip:'Find direct videos',onPressed:_findVideos,icon:const Icon(Icons.download_for_offline)),
        if(page&&!_tab.private)IconButton(tooltip:'Bookmark',onPressed:_bookmark,icon:Icon(_bookmarks.contains(_tab.url)?Icons.bookmark:Icons.bookmark_add_outlined)),
        IconButton(tooltip:'Tabs',onPressed:_showTabs,icon:Badge(label:Text(_tabs.length.toString()),child:const Icon(Icons.tab))),
        PopupMenuButton<String>(onSelected:(v){if(v=='desktop')_setDesktop(!_desktop);if(v=='private')_newTab(private:true);if(v=='new')_newTab();},itemBuilder:(_)=>[
          CheckedPopupMenuItem(value:'desktop',checked:_desktop,child:const Text('Desktop site')),
          const PopupMenuItem(value:'private',child:Text('New private tab')),
          const PopupMenuItem(value:'new',child:Text('New tab')),
        ]),
        if(page)IconButton(tooltip:'Close tab',onPressed:()=>_closeTab(_active),icon:const Icon(Icons.close)),
      ])),
      if(_tab.private)const Text('Private tab · history and bookmarks are not saved; site cookies may still be shared by Android WebView',style:TextStyle(fontSize:11)),
      if(_tab.loading)LinearProgressIndicator(value:_tab.progress==0?null:_tab.progress/100),
      Expanded(child:!page?_home():_tab.error==null?WebViewWidget(controller:_web):Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.wifi_off,size:42),const Text('Page could not be loaded'),Text(_tab.error!),FilledButton(onPressed:()=>_navigate(_tab.address.text),child:const Text('Retry'))])))),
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

