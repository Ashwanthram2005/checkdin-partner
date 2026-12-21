import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../sample.dart';
import '../shake.dart';
import '../theme.dart';
import '../widgets.dart';
import 'password.dart';

/// Sign-in: email or Hotel ID, then pick the account, then password.
class LoginScreen extends StatefulWidget {
  /// Opens on the Hotel ID tab with this ID filled in (used when switching property).
  final String? hotelId;
  const LoginScreen({super.key, this.hotelId});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _login = TextEditingController();
  final _password = TextEditingController();
  final _shake = GlobalKey<ShakeState>();
  int _mode = 0; // 0 = email, 1 = Hotel ID
  List<AccountUser> _users = const [];
  AccountUser? _user;
  bool _busy = false;
  String? _error;

  bool get _byEmail => _mode == 0;

  @override
  void initState() {
    super.initState();
    if (widget.hotelId != null) {
      _mode = 1;
      _login.text = widget.hotelId!;
    }
  }

  @override
  void dispose() {
    _login.dispose();
    _password.dispose();
    super.dispose();
  }

  void _fail(String message) {
    setState(() => _error = message);
    _shake.currentState?.shake();
  }

  Future<void> _run(Future<void> Function() job) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      api = httpApi;
      await job();
    } on ApiError catch (e) {
      if (mounted) _fail(e.message);
    } catch (_) {
      if (mounted) _fail('Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _find() async {
    final id = _login.text.trim();
    if (id.isEmpty) return _fail(_byEmail ? 'Enter your email' : 'Enter your Hotel ID');
    await _run(() async {
      final users = await findUsers(id, byEmail: _byEmail);
      if (!mounted) return;
      if (users.isEmpty) return _fail('No account found');
      setState(() {
        _users = users;
        _user = users.length == 1 ? users.first : null;
      });
    });
  }

  Future<void> _signIn() async {
    if (_password.text.isEmpty) return _fail('Enter your password');
    await _run(() async {
      await signIn(_login.text.trim(), _user!.id, _password.text, byEmail: _byEmail);
      if (mounted) Navigator.pushNamedAndRemoveUntil(context, '/home', (_) => false);
    });
  }

  void _back() => setState(() {
        if (_user != null && _users.length > 1) {
          _user = null;
        } else {
          _user = null;
          _users = const [];
        }
        _password.clear();
        _error = null;
      });

  void _sample() {
    api = SampleApi();
    Navigator.pushNamedAndRemoveUntil(context, '/home', (_) => false);
  }

  List<Widget> _step() {
    if (_users.isEmpty) {
      return [
        const Text('Partner sign in', style: TextStyle(fontSize: Fs.h2, fontWeight: FontWeight.w700)),
        const SizedBox(height: Sp.lg),
        SegmentPill(
          options: const ['Email', 'Hotel ID'],
          selected: _mode,
          track: C.bg,
          onChanged: (i) => setState(() {
            _mode = i;
            _login.clear();
            _error = null;
          }),
        ),
        const SizedBox(height: Sp.lg),
        Shake(
          key: _shake,
          child: BrandField(
            label: _byEmail ? 'Registered email' : 'Hotel ID',
            hint: _byEmail ? 'you@gmail.com' : 'Enter your Hotel ID',
            controller: _login,
            keyboard: _byEmail ? TextInputType.emailAddress : TextInputType.text,
            errorText: _error,
          ),
        ),
        const SizedBox(height: Sp.lg),
        PillBtn('Continue', kind: BtnKind.dark, height: 56, expand: true, loading: _busy, onTap: _find),
        const SizedBox(height: Sp.sm),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          TapLink('Forgot password / activate',
              onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const PasswordScreen()))),
          TapLink('Try sample data', onTap: _sample),
        ]),
        const SizedBox(height: Sp.xl),
        const Divider(height: 1),
        const SizedBox(height: Sp.lg),
        Text('New to Checkdin?', textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.md, color: C.muted)),
        const SizedBox(height: Sp.sm),
        PillBtn('List your hotel', kind: BtnKind.outline, height: 52, expand: true, onTap: listYourHotel),
      ];
    }
    final user = _user;
    if (user == null) {
      return [
        Row(children: [
          BackBtn(onTap: _back, bg: C.bg, shadow: false),
          const SizedBox(width: Sp.md),
          const Text('Who is signing in?', style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: Sp.md),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260),
          child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
            for (final u in _users)
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.sm),
                child: WhiteCard(
                  color: C.bg,
                  padding: const EdgeInsets.all(Sp.md),
                  onTap: () => setState(() => _user = u),
                  child: Row(children: [
                    IconTile(Icons.person_outline_rounded, bg: C.card),
                    const SizedBox(width: Sp.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(u.name, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700)),
                        if (u.hotelName.isNotEmpty) Text(u.hotelName, style: TextStyle(fontSize: Fs.sm, color: C.muted)),
                      ]),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ]),
                ),
              ),
          ]),
        ),
      ];
    }
    return [
      Row(children: [
        BackBtn(onTap: _back, bg: C.bg, shadow: false),
        const SizedBox(width: Sp.md),
        Expanded(child: Text('Hi, ${user.name}', style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800))),
      ]),
      const SizedBox(height: Sp.lg),
      Shake(
        key: _shake,
        child: TextField(
          controller: _password,
          obscureText: true,
          autofocus: true,
          onSubmitted: (_) => _signIn(),
          decoration: InputDecoration(
            labelText: 'Password',
            errorText: _error,
            errorMaxLines: 3,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(R.lg)),
          ),
        ),
      ),
      const SizedBox(height: Sp.lg),
      PillBtn('Sign in', kind: BtnKind.dark, height: 56, expand: true, loading: _busy, onTap: _signIn),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: -1.6, height: 1.05, color: C.ink);
    return PopScope(
      canPop: _users.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: isDesktop(context) ? _desktop(style) : Scaffold(
        body: Column(children: [
          Expanded(
            child: SafeArea(
              bottom: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(Sp.xl),
                child: Column(children: [
                  Row(children: [Image.asset('assets/logo.png', height: 36), const Spacer(), const Tag('PARTNER')]),
                  const SizedBox(height: Sp.x3),
                  Text('Your bookings,', style: style),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                    decoration: BoxDecoration(color: C.limeBg, borderRadius: BorderRadius.circular(R.lg)),
                    child: Text('by the hour.', style: style),
                  ),
                  const SizedBox(height: Sp.x3),
                  const _ArrivalCard(),
                ]),
              ),
            ),
          ),
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(24, 26, 24, 18 + MediaQuery.of(context).padding.bottom),
            decoration: BoxDecoration(
              color: C.card,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(R.xl)),
              boxShadow: kSheetShadow,
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: _step()),
          ),
        ]),
      ),
    );
  }

  /// Desktop: brand panel on the left, sign-in form on the right.
  Widget _desktop(TextStyle style) {
    final big = style.copyWith(fontSize: 56, letterSpacing: -2.4);
    return Scaffold(
      body: Row(children: [
        Expanded(
          flex: 11,
          child: Container(
            color: C.bg,
            padding: const EdgeInsets.all(Sp.x4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Image.asset('assets/logo.png', height: 40), const SizedBox(width: Sp.md), const Tag('PARTNER')]),
              const Spacer(),
              Text('Your bookings,', style: big),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                decoration: BoxDecoration(color: C.limeBg, borderRadius: BorderRadius.circular(R.lg)),
                child: Text('by the hour.', style: big),
              ),
              const SizedBox(height: Sp.lg),
              Text('Check guests in, manage rooms and see your earnings, all in one place.',
                  style: TextStyle(fontSize: Fs.lg, color: C.ink, height: 1.4)),
              const SizedBox(height: Sp.x4),
              const Padding(padding: EdgeInsets.only(left: Sp.xl), child: _ArrivalCard()),
              const Spacer(flex: 2),
              Text('Need help? hello@checkdin.in', style: TextStyle(fontSize: Fs.sm, color: C.muted)),
            ]),
          ),
        ),
        Expanded(
          flex: 9,
          child: Container(
            decoration: BoxDecoration(color: C.card, boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .06), blurRadius: 30)]),
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(Sp.x4),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: _step()),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Tilted black card, a sibling of the room key on the customer login.
/// Hotel onboarding happens on the website, not in the app.
const onboardUrl = 'https://onboard.checkdin.in/';

Future<void> listYourHotel() => launchUrl(Uri.parse(onboardUrl), mode: LaunchMode.externalApplication);

class _ArrivalCard extends StatelessWidget {
  const _ArrivalCard();
  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -0.157,
      child: Container(
        width: 266,
        padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.lg, Sp.xl, Sp.lg),
        decoration: BoxDecoration(
          color: C.inkBg,
          borderRadius: BorderRadius.circular(R.xl),
          boxShadow: const [BoxShadow(color: P.inkA28, blurRadius: 50, offset: Offset(0, 24))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('NEXT ARRIVAL', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, letterSpacing: 1.5, color: C.faint)),
                Text('2:00 PM', style: TextStyle(fontSize: Fs.h1, fontWeight: FontWeight.w700, color: C.white)),
              ]),
            ),
            Container(width: 40, height: 30, decoration: BoxDecoration(color: C.limeBg, borderRadius: BorderRadius.circular(R.sm))),
          ]),
          const SizedBox(height: Sp.lg),
          const Row(children: [Tag('3 hrs'), SizedBox(width: Sp.sm), Tag('Confirmed')]),
          const SizedBox(height: Sp.lg),
          Text('Check in with the 4-digit code', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint)),
        ]),
      ),
    );
  }
}
