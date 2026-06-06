import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/secrets.dart';
import 'services/sync_repository.dart';
import 'ui/pairing_screen.dart';
import 'ui/dashboard_screen.dart';

late SyncRepository repo;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: Secrets.supabaseUrl,
    publishableKey: Secrets.supabasePublishableKey,
  );
  repo = SyncRepository(Supabase.instance.client);
  await repo.ensureSignedIn();
  runApp(const TetherApp());
}

class TetherApp extends StatelessWidget {
  const TetherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tether',
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF4A6FA5),
        useMaterial3: true,
      ),
      home: const _Gate(),
    );
  }
}

/// Routes to pairing if no relationship yet, else to the dashboard.
class _Gate extends StatefulWidget {
  const _Gate();
  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  Map<String, dynamic>? _rel;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rel = await repo.currentRelationship();
    setState(() {
      _rel = rel;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_rel == null) {
      return PairingScreen(onPaired: _load);
    }
    return DashboardScreen(relationshipId: _rel!['id'] as String);
  }
}
