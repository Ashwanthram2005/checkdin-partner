import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../theme.dart';

/// "Overdue by 25 min" once a checked-in guest is past the booked check-out
/// time, otherwise null.
String? overdueText(Booking b, [DateTime? now]) {
  final out = b.checkOut;
  if (b.status != Status.checkedIn || out == null) return null;
  final minutes = (now ?? DateTime.now()).difference(out).inMinutes;
  return minutes < 1 ? null : 'Overdue by ${_span(minutes)}';
}

String _span(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

/// Returns true when the guest was checked out.
Future<bool> showCheckOutSheet(BuildContext context, Booking b) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CheckOutSheet(b),
    ) ??
    false;

class _CheckOutSheet extends StatefulWidget {
  final Booking b;
  const _CheckOutSheet(this.b);
  @override
  State<_CheckOutSheet> createState() => _CheckOutSheetState();
}

class _CheckOutSheetState extends State<_CheckOutSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await checkOutBooking(widget.b.id);
      if (mounted) Navigator.pop(context, true);
      return;
    } on ApiError catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Something went wrong. Please try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.xs),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: Fs.md, color: C.muted))),
          Text(value, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final b = widget.b;
    final late = overdueText(b);
    final early = b.checkOut != null && DateTime.now().isBefore(b.checkOut!);
    return BottomBar(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Check out ${b.guest}', style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800)),
        const SizedBox(height: Sp.xs),
        Text('#${b.reference}', style: TextStyle(fontSize: Fs.base, color: C.muted)),
        const SizedBox(height: Sp.md),
        if (late != null) ...[Tag(late, bg: C.redSoft, fg: C.red), const SizedBox(height: Sp.sm)],
        if (early) ...[const Tag('Leaving before the booked time'), const SizedBox(height: Sp.sm)],
        _row('Booked stay', b.stayLabel),
        _row('Booked check-in', '${dayText(b.checkIn)} ${timeText(b.checkIn)}'),
        _row('Booked check-out', '${dayText(b.checkOut)} ${timeText(b.checkOut)}'),
        if (b.payAtHotel > 0) _row('Collect at hotel', inr(b.payAtHotel)),
        const SizedBox(height: Sp.md),
        Text('This cannot be undone in the app.', style: TextStyle(fontSize: Fs.sm, color: C.muted)),
        if (_error != null) ...[
          const SizedBox(height: Sp.sm),
          Text(_error!, style: TextStyle(fontSize: Fs.base, color: C.red)),
        ],
        const SizedBox(height: Sp.lg),
        PillBtn('Confirm check-out', kind: BtnKind.dark, expand: true, loading: _busy, onTap: _confirm),
      ]),
    );
  }
}
