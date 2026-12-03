import 'package:flutter/material.dart';

import 'api.dart';
import 'theme.dart';

void open(BuildContext context, Widget screen) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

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
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text(label, style: TextStyle(fontSize: Fs.md, color: C.muted))),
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


/// On a wide window (the Windows app, or a big tablet), shows the app as a centred
/// phone-width column so every screen keeps the layout it was designed for.
class DesktopFrame extends StatelessWidget {
  static const width = 560.0;
  final Widget child;
  const DesktopFrame({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.width <= width + 80) return child;
    return ColoredBox(
      color: const Color(0xFFE6E8DF),
      child: Center(
        child: Container(
          width: width,
          decoration: BoxDecoration(
            color: C.bg,
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .08), blurRadius: 40, offset: const Offset(0, 8))],
          ),
          child: MediaQuery(data: mq.copyWith(size: Size(width, mq.size.height)), child: ClipRect(child: child)),
        ),
      ),
    );
  }
}
