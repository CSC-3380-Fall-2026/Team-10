import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import '../base_designs/sitewide/design_main.dart';
import '../firebase_options.dart';
import 'test_search_data.dart';

/// A test-only page that fills search with labeled test clubs and events.

/// Run it with (from the tiger_den folder): flutter run -t lib/dev/test_search_data_main.dart -d emulator-5554
/// Needs the seed test users (User A to User E) and the .env search keys. The normal app (lib/main.dart) is not affected.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  try {
    await dotenv.load(fileName: '.env'); // needed for search (Algolia) keys
  } on Exception catch (e) {
    debugPrint('Warning: Could not load .env file: $e');
  } on Error catch (e) {
    debugPrint('Warning: Could not load .env file: $e');
  }
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (BuildContext context, Widget? child) => Theme(
        data: context.style.theme,
        child: child!,
      ),
      home: const TestSearchDataPage(),
    ),
  );
}

class TestSearchDataPage extends StatefulWidget {
  const TestSearchDataPage({super.key});

  @override
  State<TestSearchDataPage> createState() => _TestSearchDataPageState();
}

class _TestSearchDataPageState extends State<TestSearchDataPage> {
  final List<String> _log = <String>[];
  bool _busy = false;

  void _addLog(String line) {
    if (!mounted) return;
    setState(() => _log.add(line));
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _log.clear();
    });
    try {
      await action();
      _addLog('Done!');
    } on Exception catch (e) {
      _addLog('Error: $e');
    } on Error catch (e) {
      _addLog('Error: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Test Search Data (dev only)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          FilledButton(
            onPressed: _busy
                ? null
                : () => _run(() =>
                    TestSearchData().indexExistingTestData(_addLog)),
            child: const Text('1. Add existing TEST data to search'),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy
                ? null
                : () => _run(() => TestSearchData().addTestData(_addLog)),
            child: const Text('2. Add new test clubs and events'),
          ),
          const SizedBox(height: 16),
          if (_busy) const LinearProgressIndicator(),
          for (final String line in _log)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(line),
            ),
        ],
      ),
    );
  }
}
