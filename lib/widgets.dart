import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
/// [subLines] cuts a long [sub] to that many lines.
Widget tile(IconData icon, String title, {String? sub, int? subLines, VoidCallback? onTap, Widget? trailing}) => Padding(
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
              if (sub != null && sub.isNotEmpty)
                Text(sub,
                    maxLines: subLines,
                    overflow: subLines == null ? null : TextOverflow.ellipsis,
                    style: TextStyle(fontSize: Fs.sm, color: C.muted)),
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

/// How many messages are unread.
class CountBadge extends StatelessWidget {
  final int n;
  const CountBadge(this.n, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.xxs),
        decoration: BoxDecoration(color: C.inkBg, borderRadius: BorderRadius.circular(R.pill)),
        child: Text(n > 99 ? '99+' : '$n', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w800, color: C.lime)),
      );
}

/// One chat message. Guest chat and support chat look the same.
class ChatBubble extends StatelessWidget {
  final String body, time;
  final bool mine;

  /// Who wrote it, shown above the text.
  final String name;

  /// Null hides the ticks, false is Sent, true is Read.
  final bool? read;
  const ChatBubble({super.key, required this.body, required this.time, required this.mine, this.name = '', this.read});

  @override
  Widget build(BuildContext context) => Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: Sp.sm),
          constraints: BoxConstraints(maxWidth: min(MediaQuery.of(context).size.width * .75, 560)),
          padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm),
          decoration: BoxDecoration(
            color: mine ? C.inkBg : C.card,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(R.lg),
              topRight: const Radius.circular(R.lg),
              bottomLeft: Radius.circular(mine ? R.lg : R.xs),
              bottomRight: Radius.circular(mine ? R.xs : R.lg),
            ),
          ),
          child: Column(crossAxisAlignment: mine || name.isEmpty ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
            if (name.isNotEmpty)
              Text(name, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w800, color: mine ? P.whiteA60 : C.muted)),
            Text(body, style: TextStyle(fontSize: Fs.md, color: mine ? P.grey94 : C.ink)),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(time, style: TextStyle(fontSize: Fs.xs, color: mine ? P.whiteA60 : C.muted)),
              if (read != null) ...[
                const SizedBox(width: Sp.xs),
                Icon(read! ? Icons.done_all_rounded : Icons.done_rounded,
                    size: 14, color: read! ? C.lime : P.whiteA60, semanticLabel: read! ? 'Read' : 'Sent'),
              ],
            ]),
          ]),
        ),
      );
}

/// The longest message the server takes, in guest chat and in support chat.
const maxMessage = 1000;

/// The typing box at the bottom of a chat. [above] sits over it, [error] stays until the next try.
class ChatInput extends StatelessWidget {
  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;
  final Widget? above;
  final String? error;

  /// On a computer, Enter sends and Shift+Enter starts a new line.
  final bool enterSends;
  const ChatInput(
      {super.key, required this.controller, required this.sending, required this.onSend, this.above, this.error, this.enterSends = false});

  bool get _enter => enterSends && const [TargetPlatform.windows, TargetPlatform.linux, TargetPlatform.macOS].contains(defaultTargetPlatform);

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    final enter = e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter;
    // While a word is still being composed (Tamil and other keyboards), Enter belongs to the keyboard.
    final composing = controller.value.composing.isValid && !controller.value.composing.isCollapsed;
    if (!_enter || !enter || composing || HardwareKeyboard.instance.isShiftPressed) return KeyEventResult.ignored;
    if (e is KeyDownEvent) onSend();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.lg, Sp.md + MediaQuery.of(context).padding.bottom),
        decoration: BoxDecoration(
          color: C.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(R.xl)),
          boxShadow: kSheetShadow,
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (above != null) ...[above!, gap(Sp.sm)],
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Sp.sm),
              child: Text(error!, style: TextStyle(fontSize: Fs.base, color: C.red, fontWeight: FontWeight.w600)),
            ),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: _key,
                child: TextField(
                  controller: controller,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: maxMessage,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: _enter ? 'Write a message (Shift+Enter for a new line)' : 'Write a message',
                    counterText: '',
                    filled: true,
                    fillColor: C.bg,
                    contentPadding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: Sp.md),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(R.xl), borderSide: BorderSide.none),
                  ),
                ),
              ),
            ),
            const SizedBox(width: Sp.sm),
            sending
                ? const Padding(padding: EdgeInsets.all(Sp.md), child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
                : CircleBtn(icon: Icons.send_rounded, tooltip: 'Send', onTap: onSend),
          ]),
        ]),
      );
}
