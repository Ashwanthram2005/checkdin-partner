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

/// New bookings have a 4-digit code. Bookings made before the change keep their 6-digit code.
bool isCheckInCode(String v) => RegExp(r'^(\d{4}|\d{6})$').hasMatch(v);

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
  String? _error, _notice;

  /// The server only accepts a code after this step, so it runs as soon as the sheet opens.
  @override
  void initState() {
    super.initState();
    _send();
  }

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
        String? notice;
        try {
          final r = await sendCheckInOtp(widget.b.id);
          if (r['otpSent'] == false) notice = 'Ask the guest to open their booking in Checkdin and read out the code.';
        } on ApiError catch (e) {
          if (e.status != 429) rethrow; // 429: a code went out moments ago and still works
          notice = 'A code was sent a moment ago. Ask the guest for it.';
        }
        if (mounted) {
          setState(() {
            _sent = true;
            _notice = notice;
          });
        }
      });

  Future<void> _confirm() async {
    if (!isCheckInCode(_code.text)) {
      setState(() => _error = 'Enter the 4-digit code (6 digits on older bookings)');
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
          Text(_notice ?? (_sent ? 'We sent the guest their code. Ask them for it.' : 'Send the guest their check-in code.'),
              style: TextStyle(fontSize: Fs.base, color: C.muted)),
          const SizedBox(height: Sp.lg),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            style: const TextStyle(fontSize: Fs.h1, fontWeight: FontWeight.w800, letterSpacing: 8),
            decoration: InputDecoration(
              hintText: '••••',
              errorText: _error,
              errorMaxLines: 3,
              filled: true,
              fillColor: C.bg,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(R.lg), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: Sp.lg),
          PillBtn('Confirm check-in', kind: BtnKind.dark, expand: true, loading: _busy, onTap: _confirm),
          const SizedBox(height: Sp.sm),
          Center(child: TapLink(_sent ? 'Send code again' : 'Send code to guest', onTap: _send)),
        ]),
      ),
    );
  }
}
