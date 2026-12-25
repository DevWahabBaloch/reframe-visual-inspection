import 'package:flutter/material.dart';

import '../data/services.dart';
import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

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
            style: TextButton.styleFrom(foregroundColor: context.colors.alert),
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
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            Gap.screen,
            Gap.xs,
            Gap.screen,
            Gap.screen,
          ),
          children: [
            const PageTitle('Settings'),
            const SectionTitle('Inspector name'),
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
            const SectionTitle('About your data'),
            const _Info(
              Icons.lock_outline,
              'Privacy',
              'Photos, inspections and reports are stored only on this phone. The '
                  'app has no account, no server and no analytics, and sends nothing '
                  'anywhere. The camera is used only while you take photos. Sharing a '
                  'report is your choice each time.',
            ),
            _Info(
              Icons.verified_outlined,
              'Evidence',
              'Completed inspections are signed with a key made on this phone. '
                  'Signing key fingerprint: ${_fingerprint.isEmpty ? '-' : _fingerprint}',
            ),
            const _Info(
              Icons.info_outline,
              'Limits',
              'The comparison can miss real damage and can mark harmless '
                  'differences such as dirt, reflections and shadows. It works best '
                  'in even light, with the vehicle in the same place. Times come from '
                  'this phone\'s clock. Reports record what photos show; they do not '
                  'decide who is responsible.',
            ),
            const SizedBox(height: Gap.xl),
            PressScale(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.alert,
                  side: BorderSide(color: c.alert.withValues(alpha: 0.5)),
                ),
                onPressed: _deleteAll,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete all data'),
              ),
            ),
            const SizedBox(height: Gap.l),
            Center(child: Text('Reframe 1.0.0', style: context.type.bodySmall)),
          ],
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.icon, this.title, this.body);

  final IconData icon;
  final String title, body;

  @override
  Widget build(BuildContext context) => Tile(
    padding: const EdgeInsets.all(Gap.l),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 20, color: context.colors.muted),
            const SizedBox(width: Gap.s),
            Text(title, style: context.type.titleSmall),
          ],
        ),
        const SizedBox(height: Gap.s),
        Text(body, style: context.type.bodyMedium),
      ],
    ),
  );
}
