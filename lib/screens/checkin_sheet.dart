import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';

/// Returns true when the guest was checked in.
Future<bool> showCheckInSheet(BuildContext context, Booking b) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CheckInSheet(b),
    ) ??
    false;

class _CheckInSheet extends StatefulWidget {
  final Booking b;
  const _CheckInSheet(this.b);
  @override
  State<_CheckInSheet> createState() => _CheckInSheetState();
}

class _CheckInSheetState extends State<_CheckInSheet> {
  final _code = TextEditingController();
  bool _sent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await job();
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() => _run(() async {
        await sendCheckInOtp(widget.b.id);
        if (mounted) setState(() => _sent = true);
      });

  Future<void> _confirm() async {
    if (_code.text.length != 6) {
      setState(() => _error = 'Enter the 6-digit code');
      return;
    }
    await _run(() async {
      await checkIn(widget.b.id, _code.text);
      if (mounted) Navigator.pop(context, true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: BottomBar(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Check in ${widget.b.guest}', style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800)),
          const SizedBox(height: Sp.xs),
          Text(_sent ? 'Ask the guest for the 6-digit code.' : 'First send the guest their check-in code.',
              style: TextStyle(fontSize: Fs.base, color: C.muted)),
          const SizedBox(height: Sp.lg),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            style: const TextStyle(fontSize: Fs.h1, fontWeight: FontWeight.w800, letterSpacing: 8),
            decoration: InputDecoration(
              hintText: '••••••',
              errorText: _error,
              errorMaxLines: 3,
              filled: true,
              fillColor: C.bg,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(R.lg), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: Sp.lg),
          // The guest may already have a code, so confirming never depends on sending.
          PillBtn('Confirm check-in', kind: BtnKind.dark, expand: true, loading: _busy, onTap: _confirm),
          const SizedBox(height: Sp.sm),
          Center(child: TapLink(_sent ? 'Send code again' : 'Send code to guest', onTap: _send)),
        ]),
      ),
    );
  }
}
