import 'package:flutter/material.dart';

import '../data/services.dart';
import 'theme.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _inspector = TextEditingController();
  bool _loaded = false;
  String _fingerprint = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final services = ServicesScope.of(context);
    services.store.setting('inspector').then((v) {
      if (mounted) _inspector.text = v ?? '';
    });
    services.signer.publicKey().then((key) {
      if (mounted) setState(() => _fingerprint = key.substring(0, 16));
    });
  }

  @override
  void dispose() {
    _inspector.dispose();
    super.dispose();
  }

  Future<void> _deleteAll() async {
    final services = ServicesScope.of(context);
    final navigator = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete everything?'),
        content: const Text(
          'All assets, baseline photos, inspections and reports are removed from '
          'this phone. This cannot be undone. Reports you already shared are not '
          'affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete everything'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await services.store.deleteEverything();
    await services.store.putSetting('onboarded', 'yes');
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = ServicesScope.of(context).store;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Palette.ink,
        title: const Text('Settings'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text('INSPECTOR NAME', style: labelStyle),
            TextField(
              controller: _inspector,
              textCapitalization: TextCapitalization.words,
              onChanged: (v) => store.putSetting('inspector', v.trim()),
              decoration: const InputDecoration(
                hintText: 'Printed on reports',
                helperText:
                    'Letters outside Western European languages print as ?',
              ),
            ),
            const SizedBox(height: 28),
            const Text('PRIVACY', style: labelStyle),
            const SizedBox(height: 6),
            const Text(
              'Photos, inspections and reports are stored only on this phone. The '
              'app has no account, no server and no analytics, and sends nothing '
              'anywhere. The camera is used only while you take photos. Sharing a '
              'report is your choice each time.',
            ),
            const SizedBox(height: 28),
            const Text('EVIDENCE', style: labelStyle),
            const SizedBox(height: 6),
            Text(
              'Completed inspections are signed with a key made on this phone. '
              'Signing key fingerprint: ${_fingerprint.isEmpty ? '-' : _fingerprint}',
            ),
            const SizedBox(height: 28),
            const Text('LIMITS', style: labelStyle),
            const SizedBox(height: 6),
            const Text(
              'The comparison can miss real damage and can mark harmless '
              'differences such as dirt, reflections and shadows. It works best '
              'in even light, with the vehicle in the same place. Times come from '
              'this phone\'s clock. Reports record what photos show; they do not '
              'decide who is responsible.',
            ),
            const SizedBox(height: 32),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Palette.alert),
              onPressed: _deleteAll,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete all data'),
            ),
            const SizedBox(height: 16),
            const Center(
              child: Text(
                'Reframe 1.0.0',
                style: TextStyle(color: Palette.muted, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
