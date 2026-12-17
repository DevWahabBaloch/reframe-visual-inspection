import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ui/camera_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  runApp(const ReframeApp());
}

class ReframeApp extends StatelessWidget {
  const ReframeApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Reframe',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: const CameraPage(),
  );
}
