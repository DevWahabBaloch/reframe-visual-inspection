import 'package:flutter/material.dart';

import '../data/services.dart';
import '../data/store.dart';
import 'theme.dart';

/// Names an asset and picks its standard views. Pops with the new id.
class NewAssetPage extends StatefulWidget {
  const NewAssetPage({super.key});

  @override
  State<NewAssetPage> createState() => _NewAssetPageState();
}

class _NewAssetPageState extends State<NewAssetPage> {
  final _name = TextEditingController();
  final _kind = TextEditingController();
  final _custom = TextEditingController();
  final _views = <String>[...InspectStore.defaultViewpoints];
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _kind.dispose();
    _custom.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final services = ServicesScope.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      final asset = await services.store.createAsset(
        name: _name.text,
        kind: _kind.text,
        viewpoints: _views,
      );
      navigator.pop(asset.id);
    } catch (e) {
      debugPrint('$e');
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The asset could not be saved.')),
        );
      }
    }
  }

  void _addCustom() {
    final v = _custom.text.trim();
    if (v.isEmpty || _views.contains(v)) return;
    setState(() {
      _views.add(v);
      _custom.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = _name.text.trim().isNotEmpty && _views.isNotEmpty && !_saving;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Palette.ink,
        title: const Text('New asset'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Text('NAME', style: labelStyle),
                  TextField(
                    controller: _name,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Van 12, AB12 CDE',
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text('TYPE (OPTIONAL)', style: labelStyle),
                  TextField(
                    controller: _kind,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Van, car, trailer',
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text('VIEWS TO PHOTOGRAPH', style: labelStyle),
                  const SizedBox(height: 4),
                  const Text(
                    'Each view gets one baseline photo. Remove the ones you do not need.',
                    style: TextStyle(color: Palette.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final v in _views)
                        InputChip(
                          label: Text(v),
                          onDeleted: () => setState(() => _views.remove(v)),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _custom,
                          onSubmitted: (_) => _addCustom(),
                          decoration: const InputDecoration(
                            hintText: 'Add a view, such as Roof or Dashboard',
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Add view',
                        icon: const Icon(Icons.add),
                        onPressed: _addCustom,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: ready ? _save : null,
                  child: Text(_saving ? 'Saving...' : 'Save asset'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
