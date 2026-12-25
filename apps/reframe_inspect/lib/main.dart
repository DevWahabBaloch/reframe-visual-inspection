import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'data/evidence.dart';
import 'data/services.dart';
import 'data/store.dart';
import 'ui/home_page.dart';
import 'ui/onboarding_page.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const ReframeApp());
}

/// The signing key lives in the Keychain / Keystore, not in app files.
class SecureKeyStore implements KeyStore {
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );
  static const _name = 'reframe_signing_seed';

  @override
  Future<String?> read() => _storage.read(key: _name);

  @override
  Future<void> write(String value) => _storage.write(key: _name, value: value);
}

class ReframeApp extends StatefulWidget {
  const ReframeApp({super.key, this.services});

  /// Supplied by tests; otherwise opened from app storage.
  final Services? services;

  @override
  State<ReframeApp> createState() => _ReframeAppState();
}

class _ReframeAppState extends State<ReframeApp> {
  late final Future<Services> _services = widget.services != null
      ? Future.value(widget.services)
      : _open();

  static Future<Services> _open() async {
    final directory = await getApplicationDocumentsDirectory();
    final store = await InspectStore.open(
      databasePath: p.join(directory.path, 'reframe.db'),
      root: Directory(p.join(directory.path, 'reframe')),
    );
    return Services(
      store: store,
      signer: EvidenceSigner(SecureKeyStore()),
      share: (path, subject) async {
        await Share.shareXFiles([XFile(path)], subject: subject);
      },
    );
  }

  Widget _shell(Widget home, {Services? services}) => MaterialApp(
    title: 'Reframe',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(Brightness.light),
    darkTheme: buildTheme(Brightness.dark),
    // Above the navigator so every screen, including pushed ones, sees it.
    builder: (context, child) {
      final app = AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle(Theme.of(context).brightness),
        child: child!,
      );
      return services == null
          ? app
          : ServicesScope(services: services, child: app);
    },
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
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Framed(Icons.sd_card_alert_outlined),
                    SizedBox(height: 32),
                    Text(
                      'Your inspections could not be opened. Restart the app. If '
                      'this keeps happening, free some storage space.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      final services = snapshot.data;
      return services == null
          ? _shell(const Scaffold())
          : _shell(const Gate(), services: services);
    },
  );
}

/// Shows onboarding once, then the home screen.
class Gate extends StatefulWidget {
  const Gate({super.key});

  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  bool? _seen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_seen == null) {
      ServicesScope.of(context).store.setting('onboarded').then((v) {
        if (mounted) setState(() => _seen = v == 'yes');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final seen = _seen;
    if (seen == null) return const Scaffold();
    if (seen) return const HomePage();
    return OnboardingPage(
      onDone: () async {
        await ServicesScope.of(context).store.putSetting('onboarded', 'yes');
        if (mounted) setState(() => _seen = true);
      },
    );
  }
}
