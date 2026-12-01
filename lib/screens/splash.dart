import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Opening logo animation, "lime takeover": lime floods the screen, the clock
/// mark springs in, the lime shrinks into the logo circle, then the name jumps
/// up letter by letter. Tap to skip.
class SplashScreen extends StatefulWidget {
  final WidgetBuilder next;
  const SplashScreen({super.key, required this.next});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

const _ring = 'assets/splash_ring.png';
const _check = 'assets/splash_check.png';
final _letters = [for (var i = 0; i < 8; i++) 'assets/splash_letter_$i.png'];

/// Length of the animation in seconds. All timings below are in seconds.
const _length = 3.0;

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: (_length * 1000).round()));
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
    await Future.wait([for (final a in [_ring, _check, ..._letters]) precacheImage(AssetImage(a), context)])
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

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.bg,
        body: Semantics(
          label: 'Checkdin Partner',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _leave,
            child: ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, box) => AnimatedBuilder(animation: _c, builder: (context, _) => _frame(box.biggest)),
              ),
            ),
          ),
        ),
      );

  Widget _frame(Size size) {
    final t = _c.value * _length;
    final k = math.min(1.0, size.width / 320); // shrink on very narrow phones
    final d = 128.0 * k; // width of the finished lime circle
    final centre = Offset(size.width / 2, size.height / 2 - 30 * k);

    // Lime disc: floods out from the middle, then shrinks into the logo.
    final full = math.sqrt(size.width * size.width + size.height * size.height);
    final flood = _inOut(_part(t, 0, .45));
    final shrink = _inOut(_part(t, 1.05, 1.75));
    final radius = t < .45 ? full * flood : full * math.pow((d / 2) / full, shrink).toDouble();

    // Clock mark: larger while the screen is lime.
    final markSize = d * (1.55 - .55 * shrink);
    final markW = markSize * 417 / 413, markH = markSize * 411 / 413;
    final ringScale = math.max(0.0, _back(_part(t, .3, .85), 1.8));
    final turn = -140 * math.pi / 180 * (1 - _out(_part(t, .3, 1.0)));
    final tick = _part(t, .7, 1.05);
    final tickScale = tick > 0 ? math.max(0.0, _back(tick, 3)) : 0.0;
    final markAlpha = _part(t, .3, .5);

    final nameW = 220.0 * k, nameH = nameW * 176 / 942;
    final nameY = centre.dy + d / 2 + 48 * k;
    final tag = _part(t, 2.25, 2.7);

    Widget art(String asset) => Image.asset(asset, width: markW, height: markH, fit: BoxFit.fill);

    return Stack(children: [
      Positioned.fill(child: CustomPaint(painter: _Disc(centre, radius))),
      Positioned(
        left: centre.dx - markW / 2,
        top: centre.dy - markH / 2,
        width: markW,
        height: markH,
        child: Opacity(
          opacity: markAlpha,
          child: Stack(children: [
            Transform.rotate(angle: turn, child: Transform.scale(scale: ringScale, child: art(_ring))),
            Transform.scale(scale: tickScale, child: art(_check)),
          ]),
        ),
      ),
      // The name: each letter rises from behind the line it stands on.
      Positioned(
        left: centre.dx - nameW / 2,
        top: nameY - nameH * 1.5,
        width: nameW,
        height: nameH * 2 + 2,
        child: ClipRect(
          child: Stack(children: [
            for (var i = 0; i < _letters.length; i++) _letter(i, t, nameW, nameH),
          ]),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: centre.dy + d / 2 + 100 * k - 13,
        child: Opacity(
          opacity: tag,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(R.pill)),
              child: Text(
                'PARTNER',
                style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w800, color: C.lime, letterSpacing: 3 + 6 * (1 - _out(tag))),
              ),
            ),
          ),
        ),
      ),
    ]);
  }

  Widget _letter(int i, double t, double w, double h) {
    final start = 1.6 + i * .055;
    final q = _part(t, start, start + .38);
    return Positioned(
      left: 0,
      top: h + (q > 0 ? (1 - _back(q, 1.6)) * h * 1.1 : h * 1.1),
      width: w,
      height: h,
      child: Opacity(opacity: math.min(1.0, q * 2.5), child: Image.asset(_letters[i], fit: BoxFit.fill)),
    );
  }
}

/// How far [t] is between [from] and [to], 0 to 1.
double _part(double t, double from, double to) => ((t - from) / (to - from)).clamp(0.0, 1.0).toDouble();

double _out(double x) => 1 - math.pow(1 - x, 4).toDouble();

double _inOut(double x) => x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3).toDouble() / 2;

/// Ease out that overshoots a little, then settles. Larger [s] overshoots more.
double _back(double x, double s) => 1 + (s + 1) * math.pow(x - 1, 3).toDouble() + s * math.pow(x - 1, 2).toDouble();

class _Disc extends CustomPainter {
  final Offset centre;
  final double radius;
  const _Disc(this.centre, this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    if (radius <= 0) return;
    canvas.drawCircle(centre, radius, Paint()..color = C.lime);
  }

  @override
  bool shouldRepaint(_Disc old) => old.radius != radius || old.centre != centre;
}
