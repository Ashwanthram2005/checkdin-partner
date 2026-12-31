import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'availability.dart';
import 'bookings.dart';
import 'earnings.dart';
import 'extensions.dart';
import 'more.dart';
import 'booking_detail.dart';
import 'notifications.dart';
import 'support_chat.dart';

/// Five tabs under the same floating bar style as the customer app.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  static final _all = [
    ('Home', Icons.home_rounded, const DashboardScreen()),
    ('Bookings', Icons.calendar_month_rounded, const BookingsScreen()),
    ('Rooms', Icons.bed_rounded, const AvailabilityScreen()),
    ('Earnings', Icons.account_balance_wallet_rounded, const EarningsScreen()),
    ('More', Icons.menu_rounded, const MoreScreen()),
  ];

  /// Staff who may not see money do not get the Earnings tab.
  late final List<(String, IconData, Widget)> _tabs = [
    for (final t in _all)
      if (t.$1 != 'Earnings' || api.can('finance')) t,
  ];

  late final Poller _support;

  @override
  void initState() {
    super.initState();
    supportUnread.value = 0; // not the count of the person who signed in before
    _support = Poller(const Duration(seconds: 60), _checkSupport);
    _checkSupport();
  }

  @override
  void dispose() {
    _support.dispose();
    super.dispose();
  }

  Future<void> _checkSupport() async {
    try {
      await getSupportChats();
    } catch (_) {} // only a badge: Support itself shows what went wrong
  }

  /// The tab's icon, with the unread support replies on More.
  Widget _icon(int i) {
    final icon = Icon(_tabs[i].$2, size: Ic.md, color: i == _tab ? C.lime : C.ink);
    if (_tabs[i].$1 != 'More') return icon;
    return ValueListenableBuilder<int>(
      valueListenable: supportUnread,
      builder: (_, n, __) => Badge(
        isLabelVisible: n > 0,
        label: Text(n > 99 ? '99+' : '$n'),
        backgroundColor: C.red,
        textColor: C.white,
        child: icon,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Only the open tab is built, so each one loads fresh data when opened.
    final page = _tabs[_tab].$3;
    if (isDesktop(context)) return _desktop(page);
    return Scaffold(
      body: page,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(Sp.md, Sp.sm, Sp.md, Sp.md),
          height: 68,
          decoration: BoxDecoration(
            color: C.card,
            borderRadius: BorderRadius.circular(R.pill),
            boxShadow: const [BoxShadow(color: P.inkA14, blurRadius: 34, offset: Offset(0, 12))],
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            for (var i = 0; i < _tabs.length; i++)
              Semantics(
                button: true,
                selected: i == _tab,
                label: _tabs[i].$1,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _tab = i),
                  child: Container(
                    height: 50,
                    padding: EdgeInsets.symmetric(horizontal: i == _tab ? Sp.lg : Sp.md),
                    decoration: BoxDecoration(color: i == _tab ? C.inkBg : Colors.transparent, borderRadius: BorderRadius.circular(R.pill)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      _icon(i),
                      if (i == _tab) ...[
                        const SizedBox(width: Sp.sm),
                        Text(_tabs[i].$1, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w700, color: C.lime)),
                      ],
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

extension on _HomeShellState {
  Widget _desktop(Widget page) => Scaffold(
        body: Row(children: [
          Container(
            width: 248,
            color: C.card,
            padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.xl, Sp.lg, Sp.lg),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
                child: Row(children: [
                  Image.asset('assets/logo.png', height: 30),
                  const SizedBox(width: Sp.sm),
                  const Tag('PARTNER'),
                ]),
              ),
              const SizedBox(height: Sp.x4),
              for (var i = 0; i < _tabs.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: Sp.xs),
                  child: Material(
                    color: i == _tab ? C.inkBg : Colors.transparent,
                    borderRadius: BorderRadius.circular(R.pill),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(R.pill),
                      onTap: () => setState(() => _tab = i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: Sp.md),
                        child: Row(children: [
                          _icon(i),
                          const SizedBox(width: Sp.md),
                          Text(_tabs[i].$1,
                              style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: i == _tab ? C.lime : C.ink)),
                        ]),
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              if (sampleMode) const Padding(padding: EdgeInsets.only(bottom: Sp.sm), child: Tag('SAMPLE DATA')),
              Text(api.session.name, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
              Text('Hotel ID ${api.session.hotelId}', style: TextStyle(fontSize: Fs.sm, color: C.muted)),
            ]),
          ),
          Expanded(
            // Pages opened from a tab stay inside this area, so the side menu is always there.
            child: Navigator(
              key: ValueKey(_tab),
              onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => _Page(page)),
            ),
          ),
        ]),
      );
}

/// Keeps desktop pages to a readable width.
class _Page extends StatelessWidget {
  final Widget child;
  const _Page(this.child);
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240), child: child),
      );
}

class _Today {
  final List<Booking> arrivals, requests;
  final int inHouse;
  final Map<String, dynamic> settings;
  const _Today(this.arrivals, this.inHouse, this.requests, this.settings);
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _loader = GlobalKey<LoaderState<_Today>>();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _loader.currentState?.reload());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<_Today> _load() async {
    // Only today's rows: this runs every 30 seconds.
    final got = await Future.wait([getMap('/api/partner/daily-summary?limit=100'), getExtensions(), getSettings()]);
    final day = got[0] as Map<String, dynamic>, requests = got[1] as List<Booking>, settings = got[2] as Map<String, dynamic>;
    final arrivals = [for (final r in asList(day['arrivals'])) Booking.fromJson(r)].where((b) => b.status == Status.upcoming && b.checkIn != null).toList()
      ..sort((a, b) => a.checkIn!.compareTo(b.checkIn!));
    return _Today(arrivals, int.tryParse('${asMap(day['inHouse'])['count']}') ?? 0, requests.where((b) => b.extension!.pending).toList(), settings);
  }

  @override
  Widget build(BuildContext context) {
    return Loader<_Today>(
      key: _loader,
      title: 'Home',
      back: false,
      load: _load,
      builder: (context, d, reload) {
        final arrivals = d.arrivals;
        final online = d.settings['pauseBookings'] != true;
        Widget stat(String label, int n) => Expanded(
              child: WhiteCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$n', style: const TextStyle(fontSize: Fs.h1, fontWeight: FontWeight.w800)),
                  Text(label, style: TextStyle(fontSize: Fs.sm, color: C.muted)),
                ]),
              ),
            );
        return [
          WhiteCard(
            color: online ? C.limeBg : C.redSoft,
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(online ? 'Online' : 'Offline', style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800)),
                  Text(online ? 'Guests can book you' : 'Guests cannot book you', style: const TextStyle(fontSize: Fs.sm)),
                ]),
              ),
              if (api.can('availability'))
                BrandSwitch(
                  value: online,
                  onChanged: (v) async {
                    await attempt(context, () => saveSettings({'pauseBookings': !v}), done: v ? 'You are online' : 'You are offline');
                    await reload();
                  },
                ),
            ]),
          ),
          gap(),
          Row(children: [
            stat('Arrivals today', arrivals.length),
            const SizedBox(width: Sp.sm),
            stat('Checked In', d.inHouse),
            const SizedBox(width: Sp.sm),
            stat('Requests', d.requests.length),
          ]),
          gap(),
          tile(Icons.more_time_rounded, 'Extension requests',
              sub: d.requests.isEmpty ? 'Nothing waiting' : '${d.requests.length} waiting for your answer', onTap: () async {
            await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const ExtensionsScreen()));
            reload();
          }),
          tile(Icons.notifications_none_rounded, 'Notifications', onTap: () => open(context, const NotificationsScreen())),
          const SectionLabel("Today's arrivals"),
          if (arrivals.isEmpty) empty('No more arrivals today', Icons.event_available_rounded),
          for (final b in arrivals)
            tile(Icons.person_outline_rounded, b.guest,
                sub: '${timeText(b.checkIn)} · ${b.stayLabel} · #${b.reference}', onTap: () async {
              await open(context, BookingDetailScreen(b));
              reload();
            }),
        ];
      },
    );
  }
}
