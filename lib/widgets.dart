import 'package:flutter/material.dart';

import 'api.dart';
import 'theme.dart';

Future<void> open(BuildContext context, Widget screen) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

/// Runs a server action and reports the result. Returns true when it worked.
Future<bool> attempt(BuildContext context, Future<void> Function() job, {String? done}) async {
  try {
    await job();
    if (done != null && context.mounted) toast(context, done);
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(e is ApiError ? e.message : 'Something went wrong. Please try again.'),
          backgroundColor: C.red,
          behavior: SnackBarBehavior.floating,
        ));
    }
    return false;
  }
}

/// Loads data, shows spinner / error / retry, and supports pull to refresh.
class Loader<T> extends StatefulWidget {
  final Future<T> Function() load;
  final List<Widget> Function(BuildContext context, T data, Future<void> Function() reload) builder;
  final String title;
  final bool back;
  const Loader({super.key, required this.title, required this.load, required this.builder, this.back = true});
  @override
  State<Loader<T>> createState() => LoaderState<T>();
}

class LoaderState<T> extends State<Loader<T>> {
  T? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final d = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiError ? e.message : 'Could not read the data.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final body = SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: C.ink,
        onRefresh: reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(Sp.xl),
          children: [
            if (widget.back)
              TitleBar(title: widget.title)
            else
              Row(children: [
                Expanded(child: Text(widget.title, style: const TextStyle(fontSize: Fs.h1, fontWeight: FontWeight.w800))),
                if (sampleMode) const Tag('SAMPLE DATA'),
              ]),
            const SizedBox(height: Sp.lg),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.md),
                child: WhiteCard(
                  color: C.redSoft,
                  onTap: reload,
                  child: Text('$_error\nTap to retry.', style: TextStyle(color: C.red, fontWeight: FontWeight.w600)),
                ),
              ),
            if (data == null && _error == null) const Padding(padding: EdgeInsets.all(Sp.x5), child: Center(child: CircularProgressIndicator())),
            if (data != null) ...widget.builder(context, data, reload),
          ],
        ),
      ),
    );
    return widget.back ? Scaffold(body: body) : body;
  }
}

Widget gap([double h = Sp.md]) => SizedBox(height: h);

Widget empty(String text, [IconData icon = Icons.inbox_rounded]) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.x3),
      child: Column(children: [
        IconTile(icon, bg: C.limeBg, size: 64, radius: 22),
        const SizedBox(height: Sp.md),
        Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700)),
      ]),
    );

Widget note(String text) => Padding(
      padding: const EdgeInsets.only(bottom: Sp.md),
      child: Text(text, style: TextStyle(fontSize: Fs.sm, color: C.muted, height: 1.45)),
    );

Widget infoRow(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.xs),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Flexible(child: Text(label, style: TextStyle(fontSize: Fs.md, color: C.muted))),
        const SizedBox(width: Sp.md),
        Flexible(child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700))),
      ]),
    );

/// A tappable row card, used for menus and lists.
Widget tile(IconData icon, String title, {String? sub, VoidCallback? onTap, Widget? trailing}) => Padding(
      padding: const EdgeInsets.only(bottom: Sp.sm),
      child: WhiteCard(
        padding: const EdgeInsets.all(Sp.md),
        onTap: onTap,
        child: Row(children: [
          IconTile(icon),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700)),
              if (sub != null && sub.isNotEmpty) Text(sub, style: TextStyle(fontSize: Fs.sm, color: C.muted)),
            ]),
          ),
          trailing ?? (onTap == null ? const SizedBox.shrink() : const Icon(Icons.chevron_right_rounded)),
        ]),
      ),
    );

InputDecoration boxed(String label) => InputDecoration(
      labelText: label,
      filled: true,
      fillColor: C.card,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(R.lg)),
    );

/// Covers the app when the server cannot be reached. Nothing underneath is lost.
class OfflineGate extends StatelessWidget {
  final Widget child;
  const OfflineGate({super.key, required this.child});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: offline,
        child: child,
        builder: (context, off, child) => Stack(children: [
          child!,
          if (off && !sampleMode)
            Positioned.fill(
              child: Material(
                color: C.bg,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Sp.xxl),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      empty("Can't reach Checkdin", Icons.wifi_off_rounded),
                      note('Check your internet connection and try again.'),
                      PillBtn('Try again', kind: BtnKind.dark, onTap: () => offline.value = false),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      );
}


/// Wide windows (the Windows app, large tablets) get the desktop layout: side menu,
/// wider pages, and bookings with the list and details side by side.
bool isDesktop(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

/// Slide to confirm: for steps a stray tap must not start. The finger (or mouse) has to
/// drag the knob to the end. Letting go early puts it back. Off while [onDone] is null.
class SlideBtn extends StatefulWidget {
  final String label;
  final Future<void> Function()? onDone;
  const SlideBtn(this.label, {super.key, required this.onDone});
  @override
  State<SlideBtn> createState() => _SlideBtnState();
}

class _SlideBtnState extends State<SlideBtn> {
  static const _height = 60.0, _knob = 52.0, _pad = 4.0;
  double _x = 0;
  bool _dragging = false, _busy = false;

  Future<void> _run(double end) async {
    if (_busy || widget.onDone == null) return;
    setState(() {
      _busy = true;
      _dragging = false;
      _x = end;
    });
    try {
      await widget.onDone!();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _x = 0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.onDone != null || _busy;
    return LayoutBuilder(builder: (context, box) {
      final end = box.maxWidth - _knob - 2 * _pad;
      final x = _x.clamp(0.0, end);
      return Semantics(
        button: true,
        enabled: on,
        label: widget.label,
        // Screen readers cannot drag; their double tap is a deliberate step.
        onTap: on && !_busy ? () => _run(end) : null,
        excludeSemantics: true,
        child: Container(
          height: _height,
          decoration: BoxDecoration(color: on ? C.inkBg : P.line, borderRadius: BorderRadius.circular(R.pill)),
          child: Stack(children: [
            Positioned.fill(
              left: _knob + _pad * 2,
              right: Sp.lg,
              child: Opacity(
                opacity: end <= 0 ? 1 : 1 - x / end,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(widget.label,
                        style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w800, color: on ? C.lime : C.muted2)),
                  ),
                ),
              ),
            ),
            AnimatedPositioned(
              duration: Duration(milliseconds: _dragging ? 0 : 200),
              curve: Curves.easeOut,
              left: _pad + x,
              top: _pad,
              child: GestureDetector(
                onHorizontalDragStart: on && !_busy ? (_) => setState(() => _dragging = true) : null,
                onHorizontalDragUpdate: on && !_busy ? (d) => setState(() => _x = (_x + d.delta.dx).clamp(0.0, end)) : null,
                onHorizontalDragCancel: () => setState(() => _dragging = false),
                onHorizontalDragEnd: on && !_busy
                    ? (_) {
                        if (_x >= end * .92) {
                          _run(end);
                        } else {
                          setState(() {
                            _dragging = false;
                            _x = 0;
                          });
                        }
                      }
                    : null,
                child: Container(
                  width: _knob,
                  height: _knob,
                  decoration: BoxDecoration(color: on ? C.lime : C.white, shape: BoxShape.circle),
                  child: _busy
                      ? Padding(
                          padding: const EdgeInsets.all(Sp.lg),
                          child: CircularProgressIndicator(strokeWidth: 2.4, valueColor: AlwaysStoppedAnimation(C.ink)),
                        )
                      : Icon(Icons.keyboard_double_arrow_right_rounded, color: on ? C.ink : C.muted2),
                ),
              ),
            ),
          ]),
        ),
      );
    });
  }
}
