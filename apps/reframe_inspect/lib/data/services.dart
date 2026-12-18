import 'package:flutter/widgets.dart';
import 'package:reframe_camera/reframe_camera.dart';

import 'evidence.dart';
import 'report.dart';
import 'store.dart';

typedef CameraFactory = ReframeCameraController Function(LensDirection lens);

/// Opens the share sheet for a file (so the user can save, print or send it).
typedef FileSharer = Future<void> Function(String path, String subject);

/// What the screens need from outside; replaced in tests.
class Services {
  Services({
    required this.store,
    required this.signer,
    required this.share,
    ReframeVision? vision,
    CameraFactory? createCamera,
    this.prepare = prepareWithFlutter,
  }) : vision = vision ?? ReframeVision(),
       createCamera =
           createCamera ??
           ((lens) => ReframeCameraController(lensDirection: lens));

  final InspectStore store;
  final EvidenceSigner signer;
  final FileSharer share;
  final ReframeVision vision;
  final CameraFactory createCamera;
  final PhotoPreparer prepare;
}

class ServicesScope extends InheritedWidget {
  const ServicesScope({
    super.key,
    required this.services,
    required super.child,
  });

  final Services services;

  static Services of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ServicesScope>()!.services;

  @override
  bool updateShouldNotify(ServicesScope old) => services != old.services;
}
