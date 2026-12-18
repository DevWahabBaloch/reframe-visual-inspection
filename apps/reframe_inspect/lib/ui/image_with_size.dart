import 'dart:io';

import 'package:flutter/material.dart';

/// Shows a file image at its own aspect ratio and tells [builder] how big the
/// picture is on screen, so marks can be drawn over it in fractions.
class ImageWithOverlay extends StatefulWidget {
  const ImageWithOverlay({
    super.key,
    required this.path,
    this.overlayPath,
    this.overlay,
    this.onTap,
  });

  final String path;

  /// A same-sized picture drawn over the photo (the change tint).
  final String? overlayPath;
  final Widget? overlay;

  /// Tap position as fractions (0..1) of the photo.
  final void Function(double x, double y)? onTap;

  @override
  State<ImageWithOverlay> createState() => _ImageWithOverlayState();
}

class _ImageWithOverlayState extends State<ImageWithOverlay> {
  double? _aspect;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(ImageWithOverlay old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) {
      _stop();
      _aspect = null;
      _resolve();
    }
  }

  void _resolve() {
    _stream = FileImage(File(widget.path)).resolve(const ImageConfiguration());
    _listener = ImageStreamListener((info, _) {
      if (mounted) {
        setState(() => _aspect = info.image.width / info.image.height);
      }
    }, onError: (_, _) {});
    _stream!.addListener(_listener!);
  }

  void _stop() {
    if (_listener != null) {
      _stream?.removeListener(_listener!);
    }
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final aspect = _aspect;
    if (aspect == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    return Center(
      child: AspectRatio(
        aspectRatio: aspect,
        child: LayoutBuilder(
          builder: (context, box) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: widget.onTap == null
                ? null
                : (d) => widget.onTap!(
                    (d.localPosition.dx / box.maxWidth).clamp(0.0, 1.0),
                    (d.localPosition.dy / box.maxHeight).clamp(0.0, 1.0),
                  ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.file(
                  File(widget.path),
                  fit: BoxFit.fill,
                  cacheWidth: 1400,
                ),
                if (widget.overlayPath != null)
                  Image.file(
                    File(widget.overlayPath!),
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.low,
                  ),
                if (widget.overlay != null) widget.overlay!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
