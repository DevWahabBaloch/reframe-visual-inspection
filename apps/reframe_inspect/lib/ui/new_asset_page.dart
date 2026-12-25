import 'package:flutter/material.dart';

import '../data/services.dart';
import '../data/store.dart';
import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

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
      appBar: AppBar(),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  Gap.screen,
                  Gap.xs,
                  Gap.screen,
                  Gap.screen,
                ),
                children: [
                  const PageTitle('New asset'),
                  const SizedBox(height: Gap.xl),
                  Text('Name', style: context.type.labelMedium),
                  const SizedBox(height: Gap.s),
                  TextField(
                    controller: _name,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'e.g. Van 12, AB12 CDE',
                    ),
                  ),
                  const SizedBox(height: Gap.l),
                  Text('Type (optional)', style: context.type.labelMedium),
                  const SizedBox(height: Gap.s),
                  TextField(
                    controller: _kind,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'e.g. Van, car, trailer',
                    ),
                  ),
                  const SectionTitle('Views to photograph'),
                  Text(
                    'Each view gets one baseline photo. Remove the ones you do not need.',
                    style: context.type.bodySmall,
                  ),
                  const SizedBox(height: Gap.m),
                  AnimatedSize(
                    duration: reduceMotion(context)
                        ? Duration.zero
                        : Motion.state,
                    curve: Motion.ease,
                    alignment: Alignment.topLeft,
                    child: Wrap(
                      spacing: Gap.s,
                      runSpacing: Gap.xs,
                      children: [
                        for (final v in _views)
                          InputChip(
                            key: ValueKey(v),
                            label: Text(v),
                            labelStyle: context.type.labelMedium,
                            backgroundColor: context.colors.surface,
                            side: BorderSide(color: context.colors.line),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                Corners.thumb,
                              ),
                            ),
                            deleteIcon: const Icon(Icons.close, size: 16),
                            onDeleted: () {
                              Haptics.select();
                              setState(() => _views.remove(v));
                            },
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Gap.m),
                  TextField(
                    controller: _custom,
                    textCapitalization: TextCapitalization.sentences,
                    onSubmitted: (_) => _addCustom(),
                    decoration: InputDecoration(
                      hintText: 'Add a view, e.g. Roof',
                      suffixIcon: IconButton(
                        tooltip: 'Add view',
                        icon: const Icon(Icons.add),
                        onPressed: _addCustom,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            BottomActions(
              children: [
                PressScale(
                  enabled: ready,
                  child: FilledButton(
                    onPressed: ready ? _save : null,
                    child: Text(_saving ? 'Saving...' : 'Save asset'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
