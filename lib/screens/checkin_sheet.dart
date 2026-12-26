import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'support.dart';

/// Returns true when the guest was checked in, also when the sheet was then swiped away.
Future<bool> showCheckInSheet(BuildContext context, Booking b) async {
  var checkedIn = false;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CheckInSheet(b, () => checkedIn = true),
  );
  return checkedIn;
}

/// New bookings have a 4-digit OTP. Bookings made before the change keep their 6-digit one.
bool isCheckInCode(String v) => RegExp(r'^(\d{4}|\d{6})$').hasMatch(v);

/// "30 minutes" from the server's lock message, or null when check-in is not locked for a time.
String? lockTime(ApiError e) =>
    e.code == 'TOO_MANY_ATTEMPTS' ? RegExp(r'[Ww]ait (\d+ (?:minutes?|hours?))').firstMatch(e.message)?.group(1) : null;

enum _Step { start, otp, phone, locked, done }

class _CheckInSheet extends StatefulWidget {
  final Booking b;
  final VoidCallback onCheckedIn;
  const _CheckInSheet(this.b, this.onCheckedIn);
  @override
  State<_CheckInSheet> createState() => _CheckInSheetState();
}

/// Slide to send the OTP, type it, slide to check in. The OTP, the 4 digits and the
/// number stay in the text boxes only: never saved, never logged.
class _CheckInSheetState extends State<_CheckInSheet> {
  final _otp = TextEditingController(), _digits = TextEditingController();
  final _digitsFocus = FocusNode();
  _Step _step = _Step.start;
  bool _busy = false, _idChecked = false, _byPhone = false;
  String? _error, _notice;
  String _wait = '';

  @override
  void dispose() {
    _otp.dispose();
    _digits.dispose();
    _digitsFocus.dispose();
    super.dispose();
  }

  void _go(_Step s, {String? error}) => setState(() {
        _step = s;
        _error = error;
        _digits.clear();
        _idChecked = false;
      });

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await job();
    } on ApiError catch (e) {
      if (mounted) _failed(e);
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _failed(ApiError e) {
    final wait = lockTime(e);
    if (wait != null) {
      _wait = wait;
      return _go(_Step.locked);
    }
    if (e.code == 'ALREADY_CHECKED_IN') {
      widget.onCheckedIn();
      return Navigator.pop(context);
    }
    if (_step != _Step.phone) return setState(() => _error = e.message);
    switch (e.code) {
      case 'NO_CHALLENGE' || 'TOO_MANY_ATTEMPTS':
        _go(_Step.otp, error: e.message);
      case 'OTP_INVALID' || 'OTP_REQUIRED': // a server that does not know the mobile number way yet
        setState(() => _error = 'Mobile number check-in is not available yet. Go back and use the OTP.');
      default:
        if (e.code == 'PHONE_DIGITS_MISMATCH') {
          _digits.clear();
          _digitsFocus.requestFocus();
        }
        setState(() => _error = e.message);
    }
  }

  Future<void> _send() => _run(() async {
        String? notice;
        try {
          final r = await sendCheckInOtp(widget.b.id);
          if (r['otpSent'] == false) notice = 'Ask the guest to open their booking in Checkdin and read out the OTP.';
        } on ApiError catch (e) {
          if (e.code != 'RESEND_COOLDOWN') rethrow;
          notice = 'An OTP was sent a moment ago. Ask the guest for it.';
        }
        if (!mounted) return;
        _notice = notice;
        _go(_Step.otp);
      });

  Future<void> _confirm() => _run(() async {
        _byPhone = _step == _Step.phone;
        await (_byPhone ? checkInWithPhone(widget.b.id, _digits.text) : checkIn(widget.b.id, _otp.text));
        widget.onCheckedIn();
        if (!mounted) return;
        FocusScope.of(context).unfocus();
        _otp.clear();
        _go(_Step.done);
      });

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: BottomBar(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: switch (_step) {
                _Step.start => _start(),
                _Step.otp => _otpStep(),
                _Step.phone => _phoneStep(),
                _Step.locked => _locked(),
                _Step.done => _doneStep(),
              },
            ),
          ),
        ),
      );

  Widget _title(String t, String sub) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800)),
        const SizedBox(height: Sp.xs),
        Text(sub, style: TextStyle(fontSize: Fs.base, color: C.muted, height: 1.4)),
        const SizedBox(height: Sp.lg),
      ]);

  Widget _errorLine() => _error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: Sp.md),
          child: Text(_error!, style: TextStyle(fontSize: Fs.base, color: C.red, fontWeight: FontWeight.w600)),
        );

  Widget _box(TextEditingController c, String hint, int max, {String? label, FocusNode? focus}) => TextField(
        controller: c,
        focusNode: focus,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(max)],
        onChanged: (_) => setState(() => _error = null),
        style: const TextStyle(fontSize: Fs.h1, fontWeight: FontWeight.w800, letterSpacing: 8),
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          labelStyle: TextStyle(fontSize: Fs.md, letterSpacing: 0, color: C.muted),
          hintText: hint,
          hintStyle: TextStyle(color: C.faint),
          filled: true,
          fillColor: C.bg,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(R.lg), borderSide: BorderSide.none),
        ),
      );

  Widget _idReminder() => Container(
        margin: const EdgeInsets.only(bottom: Sp.lg),
        padding: const EdgeInsets.all(Sp.md),
        decoration: BoxDecoration(color: C.limeSoft, borderRadius: BorderRadius.circular(R.lg)),
        child: Row(children: [
          const Icon(Icons.badge_outlined, size: Ic.md),
          const SizedBox(width: Sp.md),
          const Expanded(
            child: Text('Check that the main guest is 18 or older and has a government photo ID.', style: TextStyle(fontSize: Fs.base, height: 1.4)),
          ),
        ]),
      );

  List<Widget> _start() => [
        _title('Check in ${widget.b.guest}',
            '#${widget.b.reference} · ${widget.b.stayLabel} · ${dayText(widget.b.checkIn)}, ${timeText(widget.b.checkIn)}'),
        _idReminder(),
        _errorLine(),
        SlideBtn('Slide to send OTP', key: const ValueKey('send'), onDone: _send),
      ];

  List<Widget> _otpStep() => [
        _title('Enter OTP', _notice ?? 'We sent the OTP to ${widget.b.guest}. Ask them for it.'),
        _idReminder(),
        _box(_otp, '••••', 6),
        const SizedBox(height: Sp.md),
        _errorLine(),
        SlideBtn('Slide to check in', key: const ValueKey('otp'), onDone: isCheckInCode(_otp.text) ? _confirm : null),
        const SizedBox(height: Sp.sm),
        Wrap(alignment: WrapAlignment.spaceBetween, children: [
          TapLink('Send OTP again', onTap: _send),
          TapLink("Guest can't find OTP?", onTap: () {
            if (!_busy) _go(_Step.phone);
          }),
        ]),
      ];

  List<Widget> _phoneStep() => [
        _title('Check in with mobile number',
            'Ask ${widget.b.guest} for the last 4 digits of the mobile number used for this booking.'),
        _box(_digits, '••••', 4, label: 'Last 4 digits of mobile number', focus: _digitsFocus),
        Material(
          color: Colors.transparent,
          child: CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _idChecked,
            onChanged: _busy ? null : (v) => setState(() => _idChecked = v ?? false),
            title: const Text("I checked the guest's photo ID and the name matches the booking", style: TextStyle(fontSize: Fs.base)),
          ),
        ),
        const SizedBox(height: Sp.sm),
        _errorLine(),
        SlideBtn('Slide to check in', key: const ValueKey('phone'), onDone: _digits.text.length == 4 && _idChecked ? _confirm : null),
        const SizedBox(height: Sp.sm),
        Center(
          child: TapLink('Back to OTP', onTap: () {
            if (!_busy) _go(_Step.otp);
          }),
        ),
      ];

  List<Widget> _locked() => [
        Center(child: IconTile(Icons.lock_outline_rounded, bg: C.redSoft, fg: C.red, size: 64, radius: 22)),
        const SizedBox(height: Sp.lg),
        _title('Too many wrong tries', 'Check-in is locked for this booking. Wait $_wait and try again, or contact Checkdin support.'),
        PillBtn('Contact support', kind: BtnKind.dark, expand: true, onTap: () => open(context, const SupportScreen())),
        const SizedBox(height: Sp.md),
        PillBtn('Close', kind: BtnKind.outline, expand: true, onTap: () => Navigator.pop(context)),
      ];

  List<Widget> _doneStep() => [
        Center(child: IconTile(Icons.check_rounded, bg: C.limeBg, size: 64, radius: 22)),
        const SizedBox(height: Sp.lg),
        _title('Guest checked in', '${widget.b.guest} · Verified with ${_byPhone ? 'mobile number' : 'OTP'}'),
        PillBtn('Done', kind: BtnKind.dark, expand: true, onTap: () => Navigator.pop(context)),
      ];
}
