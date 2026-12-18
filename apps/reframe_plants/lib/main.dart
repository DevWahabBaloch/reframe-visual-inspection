import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'data/plant_store.dart';
import 'data/services.dart';
import 'ui/library_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  runApp(const PlantsApp());
}

class PlantsApp extends StatefulWidget {
  const PlantsApp({super.key, this.services});

  /// Supplied by tests; otherwise opened from app storage.
  final Services? services;

  @override
  State<PlantsApp> createState() => _PlantsAppState();
}

class _PlantsAppState extends State<PlantsApp> {
  late final Future<Services> _services = widget.services != null
      ? Future.value(widget.services)
      : _open();

  static Future<Services> _open() async {
    final directory = await getApplicationDocumentsDirectory();
    final store = await PlantStore.open(
      databasePath: p.join(directory.path, 'plants.db'),
      root: Directory(p.join(directory.path, 'plants')),
    );
    return Services(store: store);
  }

  Widget _shell(Widget home, {Services? services}) => MaterialApp(
    title: 'Reframe Plants',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    // Above the navigator so every screen, including pushed ones, sees it.
    builder: services == null
        ? null
        : (context, child) => ServicesScope(services: services, child: child!),
    home: home,
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<Services>(
    future: _services,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _shell(
          const Scaffold(
            body: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Your plants could not be opened. Restart the app. If this '
                  'keeps happening, free some storage space.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        );
      }
      final services = snapshot.data;
      return services == null
          ? _shell(const Scaffold())
          : _shell(const LibraryPage(), services: services);
    },
  );
}
