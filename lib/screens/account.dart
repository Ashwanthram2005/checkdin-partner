import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';
import 'login.dart';

const _roleNames = {'prole1': 'Owner', 'prole2': 'Manager', 'prole3': 'Receptionist', 'prole4': 'Housekeeping', 'prole5': 'Night Auditor'};

String roleName(String id) => _roleNames[id] ?? 'Unknown role';

// ── profile ──

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _editName(BuildContext context, String current, Future<void> Function() reload) async {
    final c = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Your name'),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.words, maxLength: 60),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (name == null || name.isEmpty || name == current || !context.mounted) return;
    final ok = await attempt(context, () => post('/api/partner/profile', {'name': name}), done: 'Name updated');
    if (ok && !sampleMode) {
      final s = httpApi.session;
      await httpApi.save(Session(token: s.token, name: name, hotelId: s.hotelId, roleId: s.roleId, userId: s.userId));
    }
    await reload();
  }

  @override
  Widget build(BuildContext context) => Loader<Map<String, dynamic>>(
        title: 'Your profile',
        load: () async {
          final me = await getMap('/api/auth/me');
          final user = me['user'] is Map ? asMap(me['user']) : me;
          return user;
        },
        builder: (context, me, reload) {
          final s = api.session;
          final name = '${me['name'] ?? s.name}';
          String v(List<String> keys) {
            for (final k in keys) {
              if (me[k] != null && '${me[k]}'.isNotEmpty) return '${me[k]}';
            }
            return '—';
          }

          return [
            WhiteCard(
              child: Column(children: [
                infoRow('Name', name),
                infoRow('Login email', v(['email', 'login_email'])),
                infoRow('Phone', v(['phone', 'mobile'])),
                infoRow('Role', roleName('${me['role_id'] ?? s.roleId}')),
                infoRow('Hotel ID', '${me['hotel_id'] ?? s.hotelId}'),
              ]),
            ),
            gap(),
            PillBtn('Edit name', kind: BtnKind.outline, expand: true, onTap: () => _editName(context, name, reload)),
            gap(),
            note('To change your email or phone, contact Checkdin support.'),
          ];
        },
      );
}

// ── change password ──

String? passwordProblem(String current, String next, String again) {
  if (current.isEmpty) return 'Enter your current password.';
  if (next.length < 8) return 'New password must be at least 8 characters.';
  if (!RegExp('[A-Za-z]').hasMatch(next) || !RegExp('[0-9]').hasMatch(next)) return 'Use at least one letter and one number.';
  if (next == current) return 'New password must be different from the current one.';
  if (next != again) return 'The new passwords do not match.';
  return null;
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _cur = TextEditingController(), _next = TextEditingController(), _again = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_cur, _next, _again]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final problem = passwordProblem(_cur.text, _next.text, _again.text);
    setState(() => _error = problem);
    if (problem != null || _busy) return;
    setState(() => _busy = true);
    final ok = await attempt(
        context,
        () => post('/api/auth/partner/change-password',
            {'currentPassword': _cur.text, 'newPassword': _next.text, 'confirmPassword': _again.text}),
        done: 'Password changed');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    Widget field(String label, TextEditingController c) => Padding(
          padding: const EdgeInsets.only(bottom: Sp.md),
          child: TextField(controller: c, obscureText: true, autocorrect: false, enableSuggestions: false, decoration: boxed(label)),
        );
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(Sp.xl), children: [
          const TitleBar(title: 'Change password'),
          gap(Sp.lg),
          field('Current password', _cur),
          field('New password', _next),
          field('Confirm new password', _again),
          note('At least 8 characters, with a letter and a number.'),
          if (_error != null) Padding(padding: const EdgeInsets.only(bottom: Sp.md), child: Text(_error!, style: TextStyle(color: C.red))),
          PillBtn('Change password', kind: BtnKind.dark, expand: true, loading: _busy, onTap: _save),
        ]),
      ),
    );
  }
}

// ── property switcher ──

class PropertiesScreen extends StatelessWidget {
  const PropertiesScreen({super.key});

  Future<void> _switch(BuildContext context, String id, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Switch to $name?'),
        content: const Text('You will be signed out, then you can sign in to that property with its Hotel ID.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay here')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Switch')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await httpApi.signOut();
    api = httpApi;
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(MaterialPageRoute<void>(builder: (_) => LoginScreen(hotelId: id)), (_) => false);
    }
  }

  @override
  Widget build(BuildContext context) => Loader<List<Map<String, dynamic>>>(
        title: 'Properties',
        load: () => getList('/api/partner/properties'),
        builder: (context, rows, _) => [
          note('Every property on your account.'),
          if (rows.isEmpty) empty('No properties found', Icons.apartment_rounded),
          for (final p in rows)
            Builder(builder: (context) {
              final id = '${p['id'] ?? p['hotel_id'] ?? ''}';
              final name = '${p['name'] ?? p['property_name'] ?? id}';
              final current = id == api.session.hotelId;
              return tile(Icons.apartment_rounded, name,
                  sub: [p['city'], p['status'], 'ID $id'].where((x) => x != null && '$x'.isNotEmpty).join(' · '),
                  trailing: current ? const Tag('Current') : null,
                  onTap: current || sampleMode ? null : () => _switch(context, id, name));
            }),
        ],
      );
}
