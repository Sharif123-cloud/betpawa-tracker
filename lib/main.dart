import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';

void main() => runApp(const BetPawaApp());

class BetPawaApp extends StatelessWidget {
  const BetPawaApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HT/FT Tracker',
      theme: ThemeData(primarySwatch: Colors.green),
      home: const MainScreen(),
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});
  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;
  late WebViewController _webViewController;
  Database? _database;
  final GlobalKey<FixturesListState> _fixturesKey = GlobalKey<FixturesListState>();

  @override
  void initState() {
    super.initState();
    _initDB();
    _initWebView();
  }

  void _initWebView() {
    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(Uri.parse('https://betpawa.ug'));
  }

  Future<void> _initDB() async {
    final dbPath = await getDatabasesPath();
    _database = await openDatabase(
      join(dbPath, 'betpawa_htft.db'),
      onCreate: (db, version) {
        return db.execute(
          'CREATE TABLE matches(id INTEGER PRIMARY KEY, md TEXT, home TEXT, away TEXT, ht_score TEXT, ft_score TEXT, winning_odd TEXT, o_11 TEXT, o_1x TEXT, o_12 TEXT, o_x1 TEXT, o_xx TEXT, o_x2 TEXT, o_21 TEXT, o_2x TEXT, o_22 TEXT)',
        );
      },
      version: 1,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('BetPawa HT/FT'),
        actions: [
          IconButton(icon: const Icon(Icons.picture_as_pdf), onPressed: _exportToPdf),
          IconButton(icon: const Icon(Icons.backup), onPressed: _exportDB),
          IconButton(icon: const Icon(Icons.restore), onPressed: _importDB),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          WebViewWidget(controller: _webViewController),
          FixturesList(key: _fixturesKey, database: _database),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
            if (index == 1) _fixturesKey.currentState?.refreshList();
          });
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.language), label: 'BetPawa Web'),
          BottomNavigationBarItem(icon: Icon(Icons.list), label: 'My Fixtures'),
        ],
      ),
      floatingActionButton: _currentIndex == 0
          ? FloatingActionButton(
              onPressed: () => _showAddFixtureSheet(),
              child: const Icon(Icons.add),
            )
          : null,
    );
  }

  void _showAddFixtureSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 16, right: 16, top: 16),
        child: AddFixtureForm(
          database: _database!,
          onSaved: () => _fixturesKey.currentState?.refreshList(),
        ),
      ),
    );
  }

  Future<void> _exportToPdf() async {
    if (_database == null) return;
    final matches = await _database!.query('matches');
    final pdf = pw.Document();
    pdf.addPage(pw.MultiPage(
      build: (pw.Context context) => [
        pw.Header(level: 0, text: 'HT/FT Data Log'),
        pw.Table.fromTextArray(
          context: context,
          headers: ['MD', 'Home', 'Away', 'HT', 'FT', 'Winning Odd'],
          data: matches.map((row) => [
            row['md'].toString(), row['home'].toString(), row['away'].toString(),
            row['ht_score'].toString(), row['ft_score'].toString(), 
            row['winning_odd'].toString()
          ]).toList(),
        ),
      ],
    ));
    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }

  Future<void> _exportDB() async {
    if (_database == null) return;
    final matches = await _database!.query('matches');
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/betpawa_backup.json');
    await file.writeAsString(jsonEncode(matches));
    await Share.shareXFiles([XFile(file.path)], text: 'BetPawa Backup');
  }

  Future<void> _importDB() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
    if (result != null && _database != null) {
      File file = File(result.files.single.path!);
      String content = await file.readAsString();
      List<dynamic> data = jsonDecode(content);
      await _database!.delete('matches');
      for (var item in data) { await _database!.insert('matches', item); }
      _fixturesKey.currentState?.refreshList();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Data Restored!')));
    }
  }
}

class AddFixtureForm extends StatefulWidget {
  final Database database;
  final VoidCallback onSaved;
  const AddFixtureForm({super.key, required this.database, required this.onSaved});

  @override
  State<AddFixtureForm> createState() => _AddFixtureFormState();
}

class _AddFixtureFormState extends State<AddFixtureForm> {
  String _md = '1';
  String? _home;
  String? _away;

  final List<String> teams = ['MCI','MUN','LIV','ARS','TOT','CHE','BHA','AST','EVE','NEW','CRY','BRE','BOU','NOT','SUN','LEE','IPS','FUL','COV','HUL'];

  Future<void> _save() async {
    if (_home == null || _away == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select both teams')));
      return;
    }
    await widget.database.insert('matches', {
      'md': _md, 'home': _home, 'away': _away,
      'ht_score': '-', 'ft_score': '-', 'winning_odd': '-',
      'o_11': '-', 'o_1x': '-', 'o_12': '-',
      'o_x1': '-', 'o_xx': '-', 'o_x2': '-',
      'o_21': '-', 'o_2x': '-', 'o_22': '-',
    });
    widget.onSaved();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text("Save Fixture", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _md,
          decoration: const InputDecoration(labelText: 'Matchday'),
          items: List.generate(34, (i) => (i + 1).toString()).map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
          onChanged: (v) => setState(() => _md = v!),
        ),
        Row(
          children: [
            Expanded(child: DropdownButtonFormField<String>(
              value: _home,
              decoration: const InputDecoration(labelText: 'Home'),
              items: teams.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
              onChanged: (v) => setState(() => _home = v),
            )),
            const SizedBox(width: 10),
            Expanded(child: DropdownButtonFormField<String>(
              value: _away,
              decoration: const InputDecoration(labelText: 'Away'),
              items: teams.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
              onChanged: (v) => setState(() => _away = v),
            )),
          ],
        ),
        const SizedBox(height: 15),
        SizedBox(width: double.infinity, child: ElevatedButton(onPressed: _save, child: const Text('SAVE FIXTURE'))),
      ],
    );
  }
}

class FixturesList extends StatefulWidget {
  final Database? database;
  const FixturesList({super.key, required this.database});

  @override
  State<FixturesList> createState() => FixturesListState();
}

class FixturesListState extends State<FixturesList> {
  List<Map<String, dynamic>> _matches = [];

  @override
  void initState() {
    super.initState();
    refreshList();
  }

  Future<void> refreshList() async {
    if (widget.database == null) return;
    final data = await widget.database!.query('matches', orderBy: 'id DESC');
    setState(() => _matches = data);
  }

  String _calculateWinningOdd(String htScore, String ftScore) {
    if (!htScore.contains('-') || !ftScore.contains('-')) return 'Pending';
    try {
      List<String> ht = htScore.split('-');
      List<String> ft = ftScore.split('-');
      
      int htHome = int.parse(ht[0]);
      int htAway = int.parse(ht[1]);
      int ftHome = int.parse(ft[0]);
      int ftAway = int.parse(ft[1]);

      String htResult = htHome > htAway ? '1' : (htHome < htAway ? '2' : 'X');
      String ftResult = ftHome > ftAway ? '1' : (ftHome < ftAway ? '2' : 'X');

      return '$htResult/$ftResult';
    } catch (e) {
      return 'Error';
    }
  }

  void _openOddsDialog(Map<String, dynamic> match) {
    final htController = TextEditingController(text: match['ht_score'] == '-' ? '' : match['ht_score']);
    final ftController = TextEditingController(text: match['ft_score'] == '-' ? '' : match['ft_score']);
    
    final c11 = TextEditingController(text: match['o_11'] == '-' ? '' : match['o_11']);
    final c1x = TextEditingController(text: match['o_1x'] == '-' ? '' : match['o_1x']);
    final c12 = TextEditingController(text: match['o_12'] == '-' ? '' : match['o_12']);
    final cx1 = TextEditingController(text: match['o_x1'] == '-' ? '' : match['o_x1']);
    final cxx = TextEditingController(text: match['o_xx'] == '-' ? '' : match['o_xx']);
    final cx2 = TextEditingController(text: match['o_x2'] == '-' ? '' : match['o_x2']);
    final c21 = TextEditingController(text: match['o_21'] == '-' ? '' : match['o_21']);
    final c2x = TextEditingController(text: match['o_2x'] == '-' ? '' : match['o_2x']);
    final c22 = TextEditingController(text: match['o_22'] == '-' ? '' : match['o_22']);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${match['home']} vs ${match['away']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(child: TextField(controller: htController, decoration: const InputDecoration(labelText: 'HT Score (1-0)'))),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(controller: ftController, decoration: const InputDecoration(labelText: 'FT Score (2-1)'))),
                ],
              ),
              const Divider(height: 20),
              const Text("Enter HT/FT Odds:", style: TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 8),
              GridView.count(
                crossAxisCount: 3, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 2.5, mainAxisSpacing: 5, crossAxisSpacing: 5,
                children: [
                  _buildOddField('1/1', c11), _buildOddField('1/X', c1x), _buildOddField('1/2', c12),
                  _buildOddField('X/1', cx1), _buildOddField('X/X', cxx), _buildOddField('X/2', cx2),
                  _buildOddField('2/1', c21), _buildOddField('2/X', c2x), _buildOddField('2/2', c22),
                ],
              )
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              String winOdd = _calculateWinningOdd(htController.text, ftController.text);
              await widget.database!.update('matches', {
                'ht_score': htController.text.isEmpty ? '-' : htController.text,
                'ft_score': ftController.text.isEmpty ? '-' : ftController.text,
                'winning_odd': winOdd,
                'o_11': c11.text, 'o_1x': c1x.text, 'o_12': c12.text,
                'o_x1': cx1.text, 'o_xx': cxx.text, 'o_x2': cx2.text,
                'o_21': c21.text, 'o_2x': c2x.text, 'o_22': c22.text,
              }, where: 'id = ?', whereArgs: [match['id']]);
              refreshList();
              Navigator.pop(context);
            },
            child: const Text('Save All'),
          ),
        ],
      ),
    );
  }

  Widget _buildOddField(String label, TextEditingController controller) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder(), contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8)),
      style: const TextStyle(fontSize: 12),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_matches.isEmpty) return const Center(child: Text('No matches saved.\nAdd from BetPawa tab.'));
    
    return ListView.builder(
      itemCount: _matches.length,
      itemBuilder: (context, index) {
        final m = _matches[index];
        bool isFinished = m['winning_odd'] != '-';
        
        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: ListTile(
            title: Text('MD ${m['md']}: ${m['home']} vs ${m['away']}', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('HT: ${m['ht_score']} | FT: ${m['ft_score']}'),
            trailing: isFinished 
              ? Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: Colors.green.withOpacity(0.2), borderRadius: BorderRadius.circular(8)),
                  child: Text('${m['winning_odd']}', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 16)),
                )
              : const Icon(Icons.edit, color: Colors.blue),
            onTap: () => _openOddsDialog(m),
          ),
        );
      },
    );
  }
}
