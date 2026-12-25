import 'package:flutter/material.dart';

import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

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
    Haptics.select();
    if (_page == _steps.length - 1) {
      widget.onDone();
    } else if (reduceMotion(context)) {
      _controller.jumpToPage(_page + 1);
    } else {
      _controller.nextPage(duration: Motion.enter, curve: Motion.ease);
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
    final c = context.colors;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Visibility.maintain(
                visible: !last,
                child: Padding(
                  padding: const EdgeInsets.only(right: Gap.s),
                  child: TextButton(
                    onPressed: widget.onDone,
                    child: const Text('Skip'),
                  ),
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  for (final (icon, title, body) in _steps)
                    Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Gap.xxl,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Center(child: Framed(icon, size: 176)),
                            const SizedBox(height: Gap.xxxl),
                            Text(title, style: context.type.displaySmall),
                            const SizedBox(height: Gap.m),
                            Text(
                              body,
                              style: context.type.bodyLarge?.copyWith(
                                color: c.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Semantics(
              label: 'Step ${_page + 1} of ${_steps.length}',
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _steps.length; i++)
                    AnimatedContainer(
                      duration: Motion.state,
                      curve: Motion.ease,
                      width: i == _page ? 24 : 6,
                      height: 6,
                      margin: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(3),
                        color: i == _page ? c.attentionFill : c.line,
                      ),
                    ),
                ],
              ),
            ),
            BottomActions(
              children: [
                const SizedBox(height: Gap.s),
                PressScale(
                  child: FilledButton(
                    onPressed: _next,
                    child: Text(last ? 'Get started' : 'Next'),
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
