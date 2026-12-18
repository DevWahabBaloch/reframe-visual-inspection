import 'dart:io';

import 'package:flutter/material.dart';
import 'package:reframe_camera/reframe_camera.dart';

import '../data/services.dart';
import 'capture_screen.dart';
import 'theme.dart';

/// Names a plant and takes its first (reference) photo. Pops with the new id.
class NewPlantPage extends StatefulWidget {
  const NewPlantPage({super.key});

  @override
  State<NewPlantPage> createState() => _NewPlantPageState();
}

class _NewPlantPageState extends State<NewPlantPage> {
  final _name = TextEditingController();
  CaptureResult? _photo;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    final photo = await Navigator.of(context).push<CaptureResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const CaptureScreen(
          title: 'Take the first photo',
          hint:
              'Frame the whole plant. Include something that never moves, '
              'like the pot, a shelf or the wall. Next time you will line '
              'up with this photo.',
        ),
      ),
    );
    if (photo != null && mounted) setState(() => _photo = photo);
  }

  Future<void> _save() async {
    final services = ServicesScope.of(context);
    final navigator = Navigator.of(context);
    final photo = _photo!;
    setState(() => _saving = true);
    try {
      final plant = await services.store.createPlant(
        name: _name.text,
        photoPath: photo.path,
        width: photo.width,
        height: photo.height,
      );
      try {
        File(photo.path).deleteSync();
      } catch (_) {}
      navigator.pop(plant.id);
    } catch (e) {
      debugPrint('$e');
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The plant could not be saved.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _photo != null && _name.text.trim().isNotEmpty && !_saving;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Palette.ink,
        title: const Text('New plant'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('NAME', style: labelStyle),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Monstera by the window',
                ),
              ),
              const SizedBox(height: 24),
              const Text('FIRST PHOTO', style: labelStyle),
              const SizedBox(height: 8),
              Expanded(
                child: _photo == null
                    ? OutlinedButton.icon(
                        onPressed: _capture,
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Take the first photo'),
                      )
                    : Column(
                        children: [
                          Expanded(
                            child: Image.file(
                              File(_photo!.path),
                              fit: BoxFit.contain,
                            ),
                          ),
                          TextButton(
                            onPressed: _capture,
                            child: const Text('Retake'),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: ready ? _save : null,
                  child: Text(_saving ? 'Saving...' : 'Save plant'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
