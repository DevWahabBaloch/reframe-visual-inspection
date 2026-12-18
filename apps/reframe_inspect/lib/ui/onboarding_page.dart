import 'package:flutter/material.dart';

import 'theme.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _controller = PageController();
  int _page = 0;

  static const _steps = [
    (
      Icons.photo_camera_outlined,
      'Photograph it once',
      'Take a baseline photo of each side of a vehicle or piece of equipment. '
          'That is what every later inspection is compared with.',
    ),
    (
      Icons.center_focus_strong_outlined,
      'Line up every time',
      'On each inspection the camera shows the baseline faintly and tells you '
          'how to move, so the new photo matches. It can take the photo for you '
          'when you are lined up and still.',
    ),
    (
      Icons.fact_check_outlined,
      'You decide what changed',
      'The app marks areas that look different. You confirm or dismiss each '
          'one, then get a signed PDF report. Suggestions can be wrong, and '
          'nothing is decided without you.',
    ),
    (
      Icons.lock_outline,
      'Stays on your phone',
      'Photos and reports are stored only on this phone. Nothing is uploaded. '
          'If you delete the app, they are gone, so share reports you need.',
    ),
  ];

  void _next() {
    if (_page == _steps.length - 1) {
      widget.onDone();
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _steps.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: widget.onDone,
                child: Text(last ? '' : 'Skip'),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  for (final (icon, title, body) in _steps)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(icon, size: 56, color: Palette.signal),
                          const SizedBox(height: 28),
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w300,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            body,
                            style: const TextStyle(
                              fontSize: 16,
                              height: 1.45,
                              color: Palette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _steps.length; i++)
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == _page ? Palette.signal : Palette.line,
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _next,
                  child: Text(last ? 'Get started' : 'Next'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
