import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

const native = MethodChannel('reporter/export');
const palette = [0xFFC62828, 0xFF1565C0, 0xFF2E7D32, 0xFFEF6C00, 0xFF6A1B9A];

bool hindi = false;
const hi = {
  'New channel': 'नया चैनल', 'Edit channel': 'चैनल बदलें', 'Channel name': 'चैनल का नाम',
  'Choose PNG logo': 'PNG लोगो चुनें', 'Logo selected, change': 'लोगो चुना गया, बदलें',
  'Cancel': 'रद्द करें', 'Save': 'सेव करें', 'Delete': 'हटाएँ', 'Duplicate': 'कॉपी बनाएँ',
  'Add channel': 'चैनल जोड़ें', 'Quick News': 'क्विक न्यूज़', 'Channels': 'चैनल',
  'Select channel (add one in Channels)': 'चैनल चुनें (चैनल टैब में जोड़ें)',
  'Portrait 9:16': 'खड़ा 9:16', 'Landscape 16:9': 'आड़ा 16:9',
  'Import video': 'वीडियो चुनें', 'Video selected, change': 'वीडियो चुना गया, बदलें',
  'Reporter name': 'रिपोर्टर का नाम', 'Location': 'स्थान', 'Preview': 'प्रीव्यू',
  'Export MP4': 'MP4 बनाएँ', 'Classic': 'क्लासिक', 'Compact': 'छोटा', 'Top': 'ऊपर',
  'Fill screen': 'स्क्रीन भरें', 'Full video': 'पूरा वीडियो', 'Save draft': 'ड्राफ़्ट सेव करें', 'Share': 'शेयर करें',
};
String t(String s) => hindi ? (hi[s] ?? s) : s;

void main() => runApp(MaterialApp(
      title: 'Reporter Studio',
      theme: ThemeData(colorSchemeSeed: const Color(0xFFC62828)),
      darkTheme: ThemeData(colorSchemeSeed: const Color(0xFFC62828), brightness: Brightness.dark),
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

  @override
  Widget build(BuildContext context) {
    if (store == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(title: const Text('Reporter Studio'), actions: [
        TextButton(
          onPressed: () => setState(() => hindi = !hindi),
          child: Text(hindi ? 'English' : 'हिन्दी'),
        ),
      ]),
      body: IndexedStack(index: tab, children: [
        QuickNews(channels: channels),
        ListView(children: [
          for (final c in channels)
            ListTile(
              leading: CircleAvatar(backgroundColor: Color(c['color'])),
              title: Text(c['name']),
              onTap: () => edit(c),
              trailing: PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'delete') return remove(c);
                  channels.add({...c, 'id': '${DateTime.now().microsecondsSinceEpoch}', 'name': '${c['name']} copy'});
                  await save();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'copy', child: Text(t('Duplicate'))),
                  PopupMenuItem(value: 'delete', child: Text(t('Delete'))),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(onPressed: () => edit(), child: Text(t('Add channel'))),
          ),
          const Center(child: Text('Developed by Mohit Kanjolia')),
        ]),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          NavigationDestination(icon: Icon(Icons.bolt), label: t('Quick News')),
          NavigationDestination(icon: Icon(Icons.tv), label: t('Channels')),
        ],
      ),
    );
  }
}

class QuickNews extends StatefulWidget {
  const QuickNews({super.key, required this.channels});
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
    var path = video;
    if (path != null) {
      // The picker returns a cache file, so keep a copy in app storage
      final dir = (await getApplicationDocumentsDirectory()).path;
      if (!path.startsWith(dir)) {
        final copy = '$dir/video_${DateTime.now().microsecondsSinceEpoch}.mp4';
        await File(path).copy(copy);
        path = copy;
      }
    }
    final data = <String, dynamic>{
      'id': id, 'channel': Map<String, dynamic>.from(c), 'video': path,
      'portrait': portrait, 'fit': fit, 'style': style, 'label': label, 'headline': headline.text,
      'ticker': ticker.text, 'reporter': reporter.text, 'location': location.text,
    };
    drafts.removeWhere((d) => d['id'] == id);
    drafts.insert(0, data);
    draftId = id;
    video = path;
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

  Future<void> export(Map<String, dynamic> c) async {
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
      saved = await native.invokeMethod<String>('export', {
        'video': video, 'portrait': portrait, 'fit': fit, 'style': style, 'label': label,
        'channel': c['name'], 'color': c['color'], 'logo': c['logo'],
        'headline': headline.text, 'ticker': ticker.text,
        'reporter': reporter.text, 'location': location.text,
      });
      status = 'Saved to Movies/ReporterStudio';
    } on PlatformException catch (e) {
      status = 'Failed: ${e.message}';
    } finally {
      timer.cancel();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> preview(Map<String, dynamic> c) async {
    try {
      final image = await native.invokeMethod<Uint8List>('preview', {
        'video': video, 'portrait': portrait, 'fit': fit, 'style': style, 'label': label,
        'channel': c['name'], 'color': c['color'], 'logo': c['logo'],
        'headline': headline.text, 'ticker': ticker.text,
        'reporter': reporter.text, 'location': location.text,
      });
      if (!mounted || image == null) return;
      await showDialog(context: context, builder: (_) => Dialog(child: Image.memory(image)));
    } on PlatformException catch (e) {
      if (mounted) setState(() => status = 'Failed: ${e.message}');
    }
  }

  Widget field(TextEditingController c, String text) =>
      TextField(controller: c, decoration: InputDecoration(labelText: t(text)));

  @override
  Widget build(BuildContext context) {
    final matches = widget.channels.where((c) => c['id'] == channelId);
    final current = matches.isEmpty ? null : matches.first;
    final channel = snapshot ?? current;
    return ListView(padding: const EdgeInsets.all(16), children: [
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
      field(headline, 'Headline / हेडलाइन'),
      field(ticker, 'Ticker / टिकर'),
      field(reporter, 'Reporter name'),
      field(location, 'Location'),
      const SizedBox(height: 16),
      OutlinedButton(
        onPressed: busy || channel == null || video == null ? null : () => preview(channel),
        child: Text(t('Preview')),
      ),
      FilledButton(
        onPressed: busy || channel == null || video == null ? null : () => export(channel),
        child: Text(t('Export MP4')),
      ),
      OutlinedButton(
        onPressed: busy || channel == null ? null : () => saveDraft(channel),
        child: Text(t('Save draft')),
      ),
      if (busy) TextButton(onPressed: () => native.invokeMethod('cancel'), child: Text(t('Cancel'))),
      Text(status, textAlign: TextAlign.center),
      if (saved != null)
        TextButton(onPressed: () => native.invokeMethod('share', saved), child: Text(t('Share'))),
      for (final d in drafts)
        ListTile(
          title: Text(d['headline'] == '' ? 'Untitled draft' : d['headline']),
          subtitle: Text('${d['channel']['name']} • ${d['label']}'),
          onTap: busy ? null : () => open(d),
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              drafts.remove(d);
              if (draftId == d['id']) draftId = null;
              await writeDrafts();
            },
          ),
        ),
    ]);
  }
}
