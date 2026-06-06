import 'package:flutter/material.dart';
import '../main.dart' show repo;

class PairingScreen extends StatefulWidget {
  final VoidCallback onPaired;
  const PairingScreen({super.key, required this.onPaired});

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  String? _myCode;
  final _codeCtrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final code = await repo.createRelationship();
    setState(() => _myCode = code);
  }

  Future<void> _join() async {
    setState(() => _error = null);
    try {
      await repo.joinRelationship(_codeCtrl.text.trim());
      widget.onPaired();
    } catch (_) {
      setState(() => _error = 'That code is invalid or already used.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pair with someone you care about')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Generate a code and share it,',
                style: TextStyle(fontSize: 16)),
            const SizedBox(height: 8),
            FilledButton(
                onPressed: _generate,
                child: const Text('Generate pair code')),
            if (_myCode != null) ...[
              const SizedBox(height: 16),
              SelectableText(_myCode!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 40, letterSpacing: 6)),
            ],
            const Divider(height: 48),
            const Text('…or enter the code they gave you:',
                style: TextStyle(fontSize: 16)),
            const SizedBox(height: 8),
            TextField(
              controller: _codeCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                  border: OutlineInputBorder(), hintText: 'ABC123'),
            ),
            const SizedBox(height: 8),
            FilledButton(onPressed: _join, child: const Text('Join')),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child:
                    Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
          ],
        ),
      ),
    );
  }
}
