import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

/// Ask for a reset email, or finish with the link from the email
/// (to activate a new account or reset a password).
class PasswordScreen extends StatefulWidget {
  const PasswordScreen({super.key});
  @override
  State<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends State<PasswordScreen> {
  final _email = TextEditingController();
  final _link = TextEditingController();
  final _pass = TextEditingController();
  final _again = TextEditingController();
  int _mode = 0; // 0 = send link, 1 = activate, 2 = reset
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_email, _link, _pass, _again]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Accepts either the code itself or the whole link from the email.
  String _token() {
    final v = _link.text.trim();
    final fromLink = Uri.tryParse(v)?.queryParameters['token'];
    return fromLink ?? v.replaceFirst(RegExp('^token=', caseSensitive: false), '');
  }

  Future<void> _submit() async {
    if (_mode == 0) {
      if (!_email.text.contains('@')) return toast(context, 'Enter your registered email');
    } else {
      if (_token().isEmpty) return toast(context, 'Paste the link from your email');
      final p = _pass.text;
      if (p.length < 8) return toast(context, 'Password must be at least 8 characters');
      if (_mode == 2 && !(RegExp('[A-Za-z]').hasMatch(p) && RegExp(r'\d').hasMatch(p))) {
        return toast(context, 'Use at least one letter and one number');
      }
      if (p != _again.text) return toast(context, 'Passwords do not match');
    }
    setState(() => _busy = true);
    final ok = await attempt(context, () async {
      if (_mode == 0) {
        await httpApi.request('/api/auth/partner/forgot-password', method: 'POST', body: {'email': _email.text.trim()}, auth: false);
      } else if (_mode == 1) {
        await httpApi.request('/api/auth/partner/activate', method: 'POST', body: {'token': _token(), 'password': _pass.text}, auth: false);
      } else {
        await httpApi.request('/api/auth/partner/reset-password',
            method: 'POST', body: {'token': _token(), 'password': _pass.text, 'confirmPassword': _again.text}, auth: false);
      }
    }, done: _mode == 0 ? 'If the email is registered, a link is on its way' : 'Done. Please sign in.');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && _mode != 0) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(Sp.xl), children: [
          const TitleBar(title: 'Password'),
          gap(Sp.lg),
          SegmentPill(options: const ['Send link', 'Activate', 'Reset'], selected: _mode, onChanged: (i) => setState(() => _mode = i)),
          gap(Sp.lg),
          if (_mode == 0)
            TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: boxed('Registered email'))
          else ...[
            TextField(controller: _link, decoration: boxed('Link from your email')),
            gap(),
            TextField(controller: _pass, obscureText: true, decoration: boxed('New password')),
            gap(),
            TextField(controller: _again, obscureText: true, decoration: boxed('Repeat password')),
          ],
          gap(Sp.lg),
          PillBtn(_mode == 0 ? 'Email me a link' : 'Save password', kind: BtnKind.dark, expand: true, loading: _busy, onTap: _submit),
        ]),
      ),
    );
  }
}
