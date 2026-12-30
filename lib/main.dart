import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

const native = MethodChannel('reporter/export');
const palette = [0xFFC62828, 0xFF1565C0, 0xFF2E7D32, 0xFFEF6C00, 0xFF6A1B9A];

const red = Color(0xFFE11D48);
bool hindi = false;

Future<List<Map<String, dynamic>>> readDrafts() async {
  final f = File('${(await getApplicationDocumentsDirectory()).path}/drafts.json');
  if (!await f.exists()) return [];
  return List<Map<String, dynamic>>.from(jsonDecode(await f.readAsString()));
}
const hi = {
  'Tagline': 'टैगलाइन',
  'Home': 'होम', 'Templates': 'टेम्पलेट', 'Projects': 'प्रोजेक्ट', 'Settings': 'सेटिंग्स',
  'Recent Projects': 'हाल के प्रोजेक्ट', 'No drafts yet': 'अभी कोई ड्राफ़्ट नहीं', 'Coming soon': 'जल्द आ रहा है',
  'New channel': 'नया चैनल', 'Edit channel': 'चैनल बदलें', 'Channel name': 'चैनल का नाम',
  'Choose PNG logo': 'PNG लोगो चुनें', 'Logo selected, change': 'लोगो चुना गया, बदलें',
  'Cancel': 'रद्द करें', 'Save': 'सेव करें', 'Delete': 'हटाएँ', 'Duplicate': 'कॉपी बनाएँ',
  'Add channel': 'चैनल जोड़ें', 'Quick News': 'क्विक न्यूज़', 'Channels': 'चैनल',
  'Select channel (add one in Channels)': 'चैनल चुनें (चैनल टैब में जोड़ें)',
  'Portrait 9:16': 'खड़ा 9:16', 'Landscape 16:9': 'आड़ा 16:9',
  'Import video': 'वीडियो चुनें', 'Video selected, change': 'वीडियो चुना गया, बदलें',
  'Reporter name': 'रिपोर्टर का नाम', 'Location': 'स्थान', 'Preview': 'प्रीव्यू', 'Play 5s preview': '5 सेकंड प्रीव्यू चलाएँ',
  'Add second video (PiP)': 'दूसरा वीडियो जोड़ें (PiP)', 'Second video selected, change': 'दूसरा वीडियो चुना गया, बदलें',
  'Second video sound': 'दूसरे वीडियो की आवाज़', 'Remove second video': 'दूसरा वीडियो हटाएँ',
  'Export MP4': 'MP4 बनाएँ', 'Classic': 'क्लासिक', 'Compact': 'छोटा', 'Top': 'ऊपर',
  'Fill screen': 'स्क्रीन भरें', 'Full video': 'पूरा वीडियो', 'Save draft': 'ड्राफ़्ट सेव करें', 'Share': 'शेयर करें',
};
String t(String s) => hindi ? (hi[s] ?? s) : s;

void main() => runApp(MaterialApp(
      title: 'Reporter Studio',
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(
            primary: red, onPrimary: Colors.white, secondaryContainer: Color(0xFF3A1422),
            surface: Color(0xFF080B11), outline: Color(0x40949FB8)),
        cardTheme: const CardThemeData(color: Color(0xFF111622)),
        navigationBarTheme: const NavigationBarThemeData(backgroundColor: Color(0xFF0B0F19)),
        inputDecorationTheme: const InputDecorationTheme(
            filled: true, fillColor: Color(0xFF0D121D), border: OutlineInputBorder()),
      ),
      home: const Home(),
    ));

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<Map<String, dynamic>> channels = [];
  File? store;
  int tab = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/channels.json');
    var list = <Map<String, dynamic>>[];
    if (await file.exists()) {
      list = List<Map<String, dynamic>>.from(jsonDecode(await file.readAsString()));
    }
    setState(() {
      store = file;
      channels = list;
    });
  }

  Future<void> save() async {
    await store!.writeAsString(jsonEncode(channels));
    setState(() {});
  }

  Future<void> edit([Map<String, dynamic>? old]) async {
    final name = TextEditingController(text: old?['name']);
    final tagline = TextEditingController(text: old?['tagline']);
    var color = old?['color'] as int? ?? palette.first;
    var logo = old?['logo'] as String?;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => AlertDialog(
          title: Text(t(old == null ? 'New channel' : 'Edit channel')),
          content: SingleChildScrollView(
            child: Column(children: [
              TextField(controller: name, decoration: InputDecoration(labelText: t('Channel name'))),
              const SizedBox(height: 10),
              TextField(controller: tagline, decoration: InputDecoration(labelText: t('Tagline'))),
              const SizedBox(height: 12),
              Wrap(spacing: 8, children: [
                for (final c in palette)
                  ChoiceChip(
                      label: const SizedBox(width: 12),
                      backgroundColor: Color(c),
                      selectedColor: Color(c),
                      selected: color == c,
                      onSelected: (_) => set(() => color = c))
              ]),
              TextButton(
                onPressed: () async {
                  final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
                  if (picked == null) return;
                  final copy = '${store!.parent.path}/logo_${DateTime.now().millisecondsSinceEpoch}.png';
                  await File(picked.path).copy(copy);
                  set(() => logo = copy);
                },
                child: Text(t(logo == null ? 'Choose PNG logo' : 'Logo selected, change')),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('Save'))),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final data = {
      'id': old?['id'] ?? '${DateTime.now().microsecondsSinceEpoch}',
      'name': name.text.trim(),
      'tagline': tagline.text.trim(),
      'color': color,
      'logo': logo,
    };
    old == null ? channels.add(data) : channels[channels.indexOf(old)] = data;
    await save();
  }

  Future<void> remove(Map<String, dynamic> c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(title: Text('Delete ${c['name']}?'), actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('Cancel'))),
        TextButton(onPressed: () => Navigator.pop(context, true), child: Text(t('Delete'))),
      ]),
    );
    if (ok != true) return;
    channels.remove(c);
    await save();
  }

  Future<void> quick({String label = 'BREAKING NEWS', Map<String, dynamic>? draft}) async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => QuickNews(channels: channels, start: label, draft: draft)));
    setState(() {});
  }

  Widget tile(String title, String sub, IconData icon, Color color, VoidCallback? onTap) => Card(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16), side: BorderSide(color: color.withAlpha(90))),
        child: ListTile(
          enabled: onTap != null,
          leading: Icon(icon, color: color),
          title: Text(t(title), style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text(t(sub)),
          onTap: onTap,
        ),
      );

  Widget box(String title, String sub, IconData icon, Color color, VoidCallback? onTap) => Card(
        margin: EdgeInsets.zero,
        color: Color.alphaBlend(color.withAlpha(30), const Color(0xFF111622)),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18), side: BorderSide(color: color.withAlpha(100))),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: color),
              const Spacer(),
              Text(t(title),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              Text(t(sub), maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
            ]),
          ),
        ),
      );

  Widget projects(int limit) => FutureBuilder<List<Map<String, dynamic>>>(
        future: readDrafts(),
        builder: (context, snap) {
          final list = (snap.data ?? []).take(limit).toList();
          if (list.isEmpty) return Padding(padding: const EdgeInsets.all(16), child: Text(t('No drafts yet')));
          return Column(children: [
            for (final d in list)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.movie_outlined, color: red),
                  title: Text(d['headline'] == '' ? t('Untitled draft') : d['headline']),
                  subtitle: Text('${d['channel']['name']} • ${d['label']}'),
                  onTap: () => quick(draft: d),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      final all = await readDrafts();
                      all.removeWhere((x) => x['id'] == d['id']);
                      await File('${store!.parent.path}/drafts.json').writeAsString(jsonEncode(all));
                      setState(() {});
                    },
                  ),
                ),
              ),
          ]);
        },
      );

  Widget channelCard(Map<String, dynamic> c) => Card(
        child: Column(children: [
          ListTile(
            leading: CircleAvatar(
                backgroundColor: Color(c['color']),
                backgroundImage: c['logo'] == null ? null : FileImage(File(c['logo']))),
            title: Text(c['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: (c['tagline'] ?? '') == '' ? null : Text(c['tagline']),
          ),
          OverflowBar(children: [
            TextButton(onPressed: () => edit(c), child: Text(t('Edit channel'))),
            TextButton(
              onPressed: () async {
                channels.add({...c, 'id': '${DateTime.now().microsecondsSinceEpoch}', 'name': '${c['name']} copy'});
                await save();
              },
              child: Text(t('Duplicate')),
            ),
            TextButton(onPressed: () => remove(c), child: Text(t('Delete'))),
          ]),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    if (store == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    const names = ['Reporter Studio', 'Channels', 'Templates', 'Projects', 'Settings'];
    const icons = [Icons.home_outlined, Icons.tv, Icons.layers_outlined, Icons.folder_outlined, Icons.settings_outlined];
    final pages = <List<Widget>>[
      [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.35,
          children: [
          box('Quick Breaking News', '1-tap broadcast pack', Icons.sensors, red, () => quick()),
          box('Quick Exclusive News', 'Verified desk look', Icons.star_outline, Colors.amber,
            () => quick(label: 'EXCLUSIVE')),
          box('Create News Video', 'Quick Studio', Icons.bolt, Colors.pinkAccent, () => quick()),
          box('Manage Channels', 'Independent branding', Icons.tv, Colors.lightBlueAccent,
            () => setState(() => tab = 1)),
          box('Open Pro Editor', 'Coming soon', Icons.layers, Colors.grey, null),
          box('Record News', 'Coming soon', Icons.videocam_outlined, Colors.grey, null),
          box('Photo Slideshow', 'Coming soon', Icons.image_outlined, Colors.grey, null),
          ],
        ),
        Padding(padding: const EdgeInsets.all(8), child: Text(t('Recent Projects'))),
        projects(3),
      ],
      [
        for (final c in channels) channelCard(c),
        FilledButton(onPressed: () => edit(), child: Text(t('Add channel'))),
      ],
      [
        for (final l in _QuickNewsState.labels)
          tile(l, 'Classic • Compact • Top', Icons.layers_outlined, red, () => quick(label: l)),
      ],
      [projects(1000)],
      [
        SwitchListTile(title: const Text('हिन्दी'), value: hindi, onChanged: (v) => setState(() => hindi = v)),
        const ListTile(title: Text('Reporter Studio'), subtitle: Text('Developed by Mohit Kanjolia')),
      ],
    ];
    return Scaffold(
      appBar: AppBar(title: Text(t(names[tab]))),
      body: ListView(key: ValueKey(tab), padding: const EdgeInsets.all(12), children: pages[tab]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          for (var i = 0; i < 5; i++)
            NavigationDestination(icon: Icon(icons[i]), label: t(i == 0 ? 'Home' : names[i])),
        ],
      ),
    );
  }
}

class QuickNews extends StatefulWidget {
  const QuickNews({super.key, required this.channels, required this.start, this.draft});
  final String start;
  final Map<String, dynamic>? draft;
  final List<Map<String, dynamic>> channels;
  @override
  State<QuickNews> createState() => _QuickNewsState();
}

class _QuickNewsState extends State<QuickNews> {
  final headline = TextEditingController(), ticker = TextEditingController();
  final reporter = TextEditingController(), location = TextEditingController();
  String? channelId, video, saved;
  String label = 'BREAKING NEWS', status = '';
  bool portrait = true, fit = false, busy = false;
  int style = 0;
  String? pipVideo;
  bool pipSound = true;
  Map<String, dynamic>? snapshot; // branding saved with the open draft
  List<Map<String, dynamic>> drafts = [];
  String? draftId;

  static const labels = [
    'BREAKING NEWS', 'EXCLUSIVE', 'LIVE', 'BIG BREAKING', 'LOCAL NEWS',
    'POLITICS', 'CRIME', 'SPORTS', 'WEATHER', 'GROUND REPORT',
    'SPECIAL REPORT', 'INTERVIEW', 'BULLETIN', 'EMERGENCY', 'PHOTO NEWS',
  ];

  @override
  void initState() {
    super.initState();
    label = widget.start;
    if (widget.channels.isNotEmpty) channelId = widget.channels.first['id'];
    if (widget.draft != null) open(widget.draft!);
    loadDrafts();
  }

  Future<File> draftFile() async =>
      File('${(await getApplicationDocumentsDirectory()).path}/drafts.json');

  Future<void> loadDrafts() async {
    final f = await draftFile();
    if (!await f.exists()) return;
    final list = List<Map<String, dynamic>>.from(jsonDecode(await f.readAsString()));
    if (mounted) setState(() => drafts = list);
  }

  Future<void> writeDrafts() async {
    await (await draftFile()).writeAsString(jsonEncode(drafts));
    if (mounted) setState(() {});
  }

  Future<void> saveDraft(Map<String, dynamic> c) async {
    final id = draftId ?? '${DateTime.now().microsecondsSinceEpoch}';
    // The picker returns a cache file, so keep a copy in app storage
    Future<String?> keep(String? path) async {
      if (path == null) return null;
      final dir = (await getApplicationDocumentsDirectory()).path;
      if (!path.startsWith(dir)) {
        final copy = '$dir/video_${DateTime.now().microsecondsSinceEpoch}.mp4';
        await File(path).copy(copy);
        return copy;
      }
      return path;
    }

    final path = await keep(video);
    final second = await keep(pipVideo);
    final data = <String, dynamic>{
      'id': id, 'channel': Map<String, dynamic>.from(c), 'video': path,
      'portrait': portrait, 'fit': fit, 'style': style, 'pip': second, 'pipSound': pipSound, 'label': label, 'headline': headline.text,
      'ticker': ticker.text, 'reporter': reporter.text, 'location': location.text,
    };
    drafts.removeWhere((d) => d['id'] == id);
    drafts.insert(0, data);
    draftId = id;
    video = path;
    pipVideo = second;
    status = 'Draft saved';
    await writeDrafts();
  }

  void open(Map<String, dynamic> d) {
    final path = d['video'] as String?;
    final found = path != null && File(path).existsSync();
    setState(() {
      draftId = d['id'];
      snapshot = Map<String, dynamic>.from(d['channel']);
      channelId = snapshot!['id'];
      video = found ? path : null;
      portrait = d['portrait'];
      fit = d['fit'] ?? false;
      final p = d['pip'] as String?;
      pipVideo = p != null && File(p).existsSync() ? p : null;
      pipSound = d['pipSound'] ?? true;
      style = d['style'] ?? 0;
      label = d['label'];
      headline.text = d['headline'];
      ticker.text = d['ticker'];
      reporter.text = d['reporter'];
      location.text = d['location'];
      saved = null;
      status = found || path == null ? 'Draft opened' : 'Video is missing, import it again';
    });
  }

  Future<void> export(Map<String, dynamic> c, {bool clip = false}) async {
    setState(() {
      busy = true;
      saved = null;
      status = 'Exporting…';
    });
    final timer = Timer.periodic(const Duration(milliseconds: 500), (_) async {
      final p = await native.invokeMethod<int>('progress');
      if (mounted && busy) setState(() => status = 'Exporting $p%');
    });
    try {
      final uri = await native.invokeMethod<String>('export', {
        'clip': clip,
        'video': video, 'portrait': portrait, 'fit': fit, 'style': style, 'pip': pipVideo, 'pipSound': pipSound, 'label': label,
        'channel': c['name'], 'color': c['color'], 'logo': c['logo'],
        'headline': headline.text, 'ticker': ticker.text,
        'reporter': reporter.text, 'location': location.text,
      });
      if (clip) {
        status = '';
        await native.invokeMethod('play', uri);
      } else {
        saved = uri;
        status = 'Saved to Movies/ReporterStudio';
      }
    } on PlatformException catch (e) {
      status = 'Failed: ${e.message}';
    } finally {
      timer.cancel();
      if (mounted) setState(() => busy = false);
    }
  }

  Uint8List? monitor;
  String signature = '';
  Timer? debounce;

  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  // Redraws the still preview shortly after any setting changes
  void refresh(Map<String, dynamic>? c) {
    if (c == null || video == null || busy) return;
    final args = {
      'video': video, 'portrait': portrait, 'fit': fit, 'style': style, 'pip': pipVideo, 'label': label,
      'channel': c['name'], 'color': c['color'], 'logo': c['logo'],
      'headline': headline.text, 'ticker': ticker.text,
      'reporter': reporter.text, 'location': location.text,
    };
    final next = jsonEncode(args);
    if (next == signature) return;
    signature = next;
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 600), () async {
      try {
        final image = await native.invokeMethod<Uint8List>('preview', args);
        if (mounted) setState(() => monitor = image);
      } on PlatformException catch (e) {
        if (mounted) setState(() => status = 'Failed: ${e.message}');
      }
    });
  }

  Widget field(TextEditingController c, String text) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextField(
            controller: c, minLines: 1, maxLines: 2,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: t(text))),
      );

  @override
  Widget build(BuildContext context) {
    final matches = widget.channels.where((c) => c['id'] == channelId);
    final current = matches.isEmpty ? null : matches.first;
    final channel = snapshot ?? current;
    refresh(channel);
    final ready = !busy && channel != null && video != null;
    return Scaffold(
      appBar: AppBar(title: Text(t('Quick News')), actions: [
        IconButton(
          icon: const Icon(Icons.save_outlined),
          onPressed: busy || channel == null ? null : () => saveDraft(channel),
        ),
      ]),
      body: Column(children: [
        Container(
          height: 230, width: double.infinity, color: Colors.black,
          alignment: Alignment.center,
          child: monitor == null
              ? Text(t('Import video to see preview'))
              : Image.memory(monitor!, gaplessPlayback: true),
        ),
        Expanded(child: ListView(padding: const EdgeInsets.all(16), children: [
      DropdownButton<String>(
        isExpanded: true,
        hint: Text(t('Select channel (add one in Channels)')),
        value: current?['id'],
        items: [for (final c in widget.channels) DropdownMenuItem(value: c['id'], child: Text(c['name']))],
        onChanged: (v) => setState(() {
          channelId = v;
          snapshot = null;
        }),
      ),
      SegmentedButton<bool>(
        segments: [
          ButtonSegment(value: true, label: Text(t('Portrait 9:16'))),
          ButtonSegment(value: false, label: Text(t('Landscape 16:9'))),
        ],
        selected: {portrait},
        onSelectionChanged: (v) => setState(() => portrait = v.first),
      ),
      const SizedBox(height: 8),
      SegmentedButton<bool>(
        segments: [
          ButtonSegment(value: false, label: Text(t('Fill screen'))),
          ButtonSegment(value: true, label: Text(t('Full video'))),
        ],
        selected: {fit},
        onSelectionChanged: (v) => setState(() => fit = v.first),
      ),
      SegmentedButton<int>(
        segments: [
          ButtonSegment(value: 0, label: Text(t('Classic'))),
          ButtonSegment(value: 1, label: Text(t('Compact'))),
          ButtonSegment(value: 2, label: Text(t('Top'))),
        ],
        selected: {style},
        onSelectionChanged: (v) => setState(() => style = v.first),
      ),
      DropdownButton<String>(
        isExpanded: true,
        value: label,
        items: [for (final l in labels) DropdownMenuItem(value: l, child: Text(l))],
        onChanged: (v) => setState(() => label = v!),
      ),
      if (snapshot != null) Text('Draft branding: ${snapshot!['name']}'),
      OutlinedButton(
        onPressed: () async {
          final picked = await ImagePicker().pickVideo(source: ImageSource.gallery);
          if (picked != null) setState(() => video = picked.path);
        },
        child: Text(t(video == null ? 'Import video' : 'Video selected, change')),
      ),
      OutlinedButton(
        onPressed: () async {
          final picked = await ImagePicker().pickVideo(source: ImageSource.gallery);
          if (picked != null) setState(() => pipVideo = picked.path);
        },
        child: Text(t(pipVideo == null ? 'Add second video (PiP)' : 'Second video selected, change')),
      ),
      if (pipVideo != null) ...[
        SwitchListTile(
          title: Text(t('Second video sound')),
          value: pipSound,
          onChanged: (v) => setState(() => pipSound = v),
        ),
        TextButton(
          onPressed: () => setState(() => pipVideo = null),
          child: Text(t('Remove second video')),
        ),
      ],
      field(headline, 'Headline / हेडलाइन'),
      field(ticker, 'Ticker / टिकर'),
      field(reporter, 'Reporter name'),
      field(location, 'Location'),
      const SizedBox(height: 16),
      Text(status, textAlign: TextAlign.center),
      if (busy) TextButton(onPressed: () => native.invokeMethod('cancel'), child: Text(t('Cancel'))),
      if (saved != null)
        TextButton(onPressed: () => native.invokeMethod('share', saved), child: Text(t('Share'))),
        ])),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: ready ? () => export(channel!, clip: true) : null,
                child: Text(t('Play 5s preview')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: ready ? () => export(channel!) : null,
                child: Text(t('Export MP4')),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
