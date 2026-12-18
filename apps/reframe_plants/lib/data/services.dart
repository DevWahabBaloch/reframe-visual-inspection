import 'package:flutter/widgets.dart';
import 'package:reframe_camera/reframe_camera.dart';

import 'plant_store.dart';

typedef CameraFactory = ReframeCameraController Function(LensDirection lens);

/// What the screens need from outside; replaced in tests.
class Services {
  Services({
    required this.store,
    ReframeVision? vision,
    CameraFactory? createCamera,
  }) : vision = vision ?? ReframeVision(),
       createCamera =
           createCamera ??
           ((lens) => ReframeCameraController(lensDirection: lens));

  final PlantStore store;
  final ReframeVision vision;
  final CameraFactory createCamera;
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
