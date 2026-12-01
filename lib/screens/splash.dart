import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Opening logo animation. The lime circle pops in, the clock ring sweeps
/// round, the tick is drawn, then the mark slides left to reveal the name.
/// Tap to skip. The artwork is the real logo, only uncovered piece by piece.
class SplashScreen extends StatefulWidget {
  final WidgetBuilder next;
  const SplashScreen({super.key, required this.next});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

const _ring = 'assets/splash_ring.png';
const _check = 'assets/splash_check.png';
const _word = 'assets/logo_word_ink.png';

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  bool _started = false;
  bool _left = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _play();
  }

  Future<void> _play() async {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    // Decode the artwork first so no piece pops in late.
    await Future.wait([for (final a in const [_ring, _check, _word]) precacheImage(AssetImage(a), context)])
        .timeout(const Duration(seconds: 1), onTimeout: () => const []);
    if (!mounted || _left) return;
    if (reduceMotion) {
      _c.value = 1;
    } else {
      await _c.forward().orCancel.catchError((Object _) {});
    }
    if (!mounted || _left) return; // skipped by a tap
    await Future<void>.delayed(const Duration(milliseconds: 450));
    _leave();
  }

  void _leave() {
    if (!mounted || _left) return;
    _left = true;
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (context, _, __) => widget.next(context),
      transitionsBuilder: (_, animation, __, child) => FadeTransition(opacity: animation, child: child),
    ));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _at(double from, double to, [Curve curve = Curves.easeInOutCubic]) =>
      curve.transform(((_c.value - from) / (to - from)).clamp(0.0, 1.0).toDouble());

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.bg,
        body: Semantics(
          label: 'Checkdin Partner',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _leave,
            child: LayoutBuilder(
              builder: (context, box) => AnimatedBuilder(animation: _c, builder: (context, _) => _frame(box.biggest)),
            ),
          ),
        ),
      );

  Widget _frame(Size size) {
    // d = width of the lime circle; the other sizes follow the logo lockup.
    final d = math.min(84.0, (size.width - Sp.x5) / 3.338);
    final s = d / 413; // screen units per artwork pixel
    final lockup = d * 3.338;

    final pop = _at(0.0, 0.22, Curves.easeOutBack);
    final ring = _at(0.12, 0.52);
    final check = _at(0.46, 0.66, Curves.easeOut);
    final bump = 1 + 0.07 * math.sin(math.pi * _at(0.64, 0.78, Curves.linear));
    final slide = _at(0.68, 0.90);
    final tag = _at(0.84, 1.0, Curves.easeOut);

    final top = size.height / 2 - d / 2 - Sp.xl;
    final left = _lerp((size.width - d) / 2, (size.width - lockup) / 2, slide);

    return Stack(children: [
      Positioned(
        left: left,
        top: top,
        width: 417 * s,
        height: 411 * s,
        child: Transform.scale(
          scale: pop * bump,
          child: Stack(fit: StackFit.expand, children: [
            Positioned(
              left: 2 * s,
              top: 2 * s,
              width: 413 * s,
              height: 407 * s,
              child: DecoratedBox(decoration: ShapeDecoration(color: C.lime, shape: const OvalBorder())),
            ),
            ClipPath(clipper: _Sweep(ring), child: Image.asset(_ring, fit: BoxFit.fill)),
            ClipPath(clipper: _Tick(check), child: Image.asset(_check, fit: BoxFit.fill)),
          ]),
        ),
      ),
      Positioned(
        left: left + d * 1.066,
        top: top + d * (0.493 - 0.025 - 0.212),
        child: ClipRect(
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: slide,
            child: Image.asset(_word, width: d * 2.272, height: d * 0.4246),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: top + d + Sp.xl,
        child: Opacity(
          opacity: tag,
          child: Transform.translate(offset: Offset(0, 10 * (1 - tag)), child: const Center(child: Tag('PARTNER'))),
        ),
      ),
    ]);
  }
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// Uncovers the ring clockwise, starting at the gap near 2 o'clock.
class _Sweep extends CustomClipper<Path> {
  final double t;
  const _Sweep(this.t);

  @override
  Path getClip(Size size) {
    if (t >= 1) return Path()..addRect(Offset.zero & size);
    if (t <= 0) return Path();
    final centre = Offset(size.width * 208.5 / 417, size.height * 206.5 / 411);
    const start = -math.pi / 6; // 60 degrees clockwise from 12 o'clock
    return Path()
      ..moveTo(centre.dx, centre.dy)
      ..arcTo(Rect.fromCircle(center: centre, radius: size.width), start, t * 2 * math.pi, false)
      ..close();
  }

  @override
  bool shouldReclip(_Sweep old) => old.t != t;
}

/// Uncovers the tick along the way a pen would draw it.
class _Tick extends CustomClipper<Path> {
  final double t;
  const _Tick(this.t);

  @override
  Path getClip(Size size) {
    if (t >= 1) return Path()..addRect(Offset.zero & size);
    final path = Path();
    if (t <= 0) return path;
    final s = size.width / 417;
    final a = Offset(146, 194) * s, b = Offset(207, 238) * s, c = Offset(308, 128) * s;
    final first = (b - a).distance, second = (c - b).distance;
    final drawn = t * (first + second);
    final radius = 30 * s;
    void stroke(Offset from, Offset to, double length) {
      // Round dots close together give a thick line with round ends.
      final n = (length / (radius / 4)).ceil();
      for (var i = 0; i <= n; i++) {
        final at = Offset.lerp(from, to, (n == 0 ? 0 : i / n) * math.min(1.0, length / (to - from).distance))!;
        path.addOval(Rect.fromCircle(center: at, radius: radius));
      }
    }

    stroke(a, b, math.min(drawn, first));
    if (drawn > first) stroke(b, c, drawn - first);
    return path;
  }

  @override
  bool shouldReclip(_Tick old) => old.t != t;
}
