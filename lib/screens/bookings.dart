import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../services.dart';
import '../theme.dart';
import '../widgets.dart';
import 'booking_detail.dart';
import 'checkin_sheet.dart';
import 'checkout_sheet.dart';

const _tabs = <String, Set<Status>>{
  'Confirmed': {Status.upcoming},
  'Checked In': {Status.checkedIn},
  'Checked Out': {Status.completed},
  'Other': {Status.awaitingPayment, Status.cancelled, Status.expired, Status.noShow},
};

class BookingsScreen extends StatefulWidget {
  const BookingsScreen({super.key});
  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> with WidgetsBindingObserver {
  List<Booking>? _all;
  String? _error;
  String _tab = _tabs.keys.first;
  String _query = '';
  Category _cat = Category.all;
  DateTime? _day;
  String? _pay;
  Offered? _offered;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    // New bookings appear on their own while the app is open.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      final list = await getBookings();
      Offered? offered;
      try {
        offered = Offered.fromServices(await getMap('/api/partner/services'));
      } catch (_) {
        offered = _offered; // keep the last answer; fall back to the bookings below
      }
      if (!mounted) return;
      setState(() {
        _all = list;
        _offered = offered;
        if (!categoriesFor(_offeredNow).contains(_cat)) _cat = Category.all;
        _error = null;
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not read the bookings.');
    }
  }

  Offered get _offeredNow => _offered ?? Offered.fromBookings(_all ?? const []);

  bool get _filtered => _day != null || _pay != null || _cat != Category.all || _query.isNotEmpty;

  List<Booking> get _rows {
    final rows = applyFilters(_all ?? const <Booking>[],
        statuses: _tabs[_tab]!, category: _cat, query: _query, day: _day, payment: _pay);
    final soonestFirst = _tab == 'Confirmed' || _tab == 'Checked In';
    final epoch = DateTime(2000);
    rows.sort((a, b) {
      final c = (a.checkIn ?? epoch).compareTo(b.checkIn ?? epoch);
      return soonestFirst ? c : -c;
    });
    return rows;
  }

  String? _selected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < 760) return _list(context, wide: false);
        final rows = _rows;
        Booking? sel;
        for (final b in rows) {
          if (b.id == _selected) sel = b;
        }
        sel ??= rows.isEmpty ? null : rows.first;
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: box.maxWidth < 1000 ? 360 : 440, child: _list(context, wide: true, selected: sel?.id)),
          const VerticalDivider(width: 1),
          Expanded(
            child: sel == null
                ? Center(child: empty('Pick a booking to see its details', Icons.event_note_rounded))
                : BookingDetailScreen(sel, key: ValueKey('${sel.id}-${sel.status}'), onDone: _load),
          ),
        ]);
      });

  Widget _list(BuildContext context, {required bool wide, String? selected}) {
    final rows = _rows;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: C.ink,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(Sp.xl),
          children: [
            Row(children: [
              const Expanded(child: Text('Bookings', style: TextStyle(fontSize: Fs.h1, fontWeight: FontWeight.w800))),
              if (sampleMode) const Tag('SAMPLE DATA'),
            ]),
            const SizedBox(height: Sp.lg),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Search guest or booking ID',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: C.card,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(R.pill), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: Sp.md),
            _categories(),
            const SizedBox(height: Sp.sm),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final e in _tabs.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: Sp.sm),
                    child: ChoiceChip(
                      label: Text('${e.key}  ${(_all ?? const <Booking>[]).where((b) => e.value.contains(b.status) && _cat.matches(b)).length}'),
                      selected: _tab == e.key,
                      showCheckmark: false,
                      selectedColor: C.inkBg,
                      backgroundColor: C.card,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      labelStyle: TextStyle(fontWeight: FontWeight.w700, color: _tab == e.key ? C.lime : C.ink),
                      onSelected: (_) => setState(() => _tab = e.key),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: Sp.sm),
            _moreFilters(),
            const SizedBox(height: Sp.md),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.md),
                child: WhiteCard(
                  color: C.redSoft,
                  onTap: _load,
                  child: Text('$_error\nTap to retry.', style: TextStyle(color: C.red, fontWeight: FontWeight.w600)),
                ),
              ),
            if (_all == null && _error == null)
              const Padding(padding: EdgeInsets.all(Sp.x5), child: Center(child: CircularProgressIndicator()))
            else if (_all != null && rows.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Sp.x4),
                child: Column(children: [
                  IconTile(Icons.event_busy_rounded, bg: C.limeBg, size: 72, radius: 24),
                  const SizedBox(height: Sp.lg),
                  const Text('No bookings here', style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800)),
                  if (_filtered) ...[
                    const SizedBox(height: Sp.sm),
                    TapLink('Clear filters', onTap: _clear),
                  ],
                ]),
              ),
            for (final b in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.md),
                child: BookingCard(
                  b,
                  selected: wide && b.id == selected,
                  onTap: () async {
                    if (wide) return setState(() => _selected = b.id);
                    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => BookingDetailScreen(b)));
                    _load();
                  },
                  onCheckIn: () async {
                    if (await showCheckInSheet(context, b)) _load();
                  },
                  onCheckOut: () async {
                    await showCheckOutSheet(context, b);
                    _load(); // reload even after an error, to show what the server saved
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

extension on _BookingsScreenState {
  void _clear() => setState(() {
        _cat = Category.all;
        _day = null;
        _pay = null;
      });

  /// All bookings / Hourly Stay / Day Use / Full Day Stay, only those the hotel offers.
  Widget _categories() {
    final cats = categoriesFor(_offeredNow);
    if (cats.length < 2) return const SizedBox.shrink();
    final all = _all ?? const <Booking>[];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(R.pill)),
      child: Row(children: [
        for (final c in cats)
          Expanded(
            child: Semantics(
              selected: _cat == c,
              button: true,
              child: GestureDetector(
                onTap: () => setState(() => _cat = c),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(vertical: Sp.sm + 2),
                  decoration: BoxDecoration(color: _cat == c ? C.limeBg : Colors.transparent, borderRadius: BorderRadius.circular(R.pill)),
                  // Four types must fit side by side on a small phone.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Sp.xs),
                      child: Text(
                        '${switch (c) { Category.all => 'All', Category.hourly => 'Hourly', Category.dayUse => 'Day Use', Category.fullDay => 'Full day' }}  ${all.where(c.matches).length}',
                        style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: C.ink),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  /// Check-in date, payment status and clear.
  Widget _moreFilters() {
    final pays = {for (final b in _all ?? const <Booking>[]) if (b.paymentStatus.isNotEmpty) b.paymentStatus}.toList()..sort();
    return Wrap(spacing: Sp.sm, runSpacing: Sp.sm, crossAxisAlignment: WrapCrossAlignment.center, children: [
      ActionChip(
        avatar: const Icon(Icons.event_rounded, size: 18),
        label: Text(_day == null ? 'Check-in date' : dayText(_day)),
        backgroundColor: _day == null ? C.card : C.limeBg,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        onPressed: () async {
          final now = DateTime.now();
          final d = await showDatePicker(
            context: context,
            initialDate: _day ?? now,
            firstDate: DateTime(now.year - 2),
            lastDate: DateTime(now.year + 2),
          );
          if (d != null) setState(() => _day = d);
        },
      ),
      PopupMenuButton<String>(
        tooltip: 'Payment status',
        onSelected: (v) => setState(() => _pay = v.isEmpty ? null : v),
        itemBuilder: (_) => [
          const PopupMenuItem(value: '', child: Text('Any payment')),
          for (final p in pays) PopupMenuItem(value: p, child: Text(p)),
        ],
        child: Chip(
          avatar: const Icon(Icons.payments_rounded, size: 18),
          label: Text(_pay ?? 'Payment'),
          backgroundColor: _pay == null ? C.card : C.limeBg,
          side: BorderSide.none,
          shape: const StadiumBorder(),
        ),
      ),
      if (_day != null || _pay != null || _cat != Category.all) TapLink('Clear filters', onTap: _clear),
    ]);
  }
}

class StatusTag extends StatelessWidget {
  final Status status;
  const StatusTag(this.status, {super.key});
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      Status.upcoming => (C.limeBg, C.ink),
      Status.checkedIn => (C.inkBg, C.lime),
      Status.completed || Status.awaitingPayment => (C.bg, C.muted),
      _ => (C.redSoft, C.red),
    };
    return Tag('● ${status.label}', bg: bg, fg: fg);
  }
}

class BookingCard extends StatelessWidget {
  final Booking b;
  final VoidCallback onTap, onCheckIn, onCheckOut;
  final bool selected;
  const BookingCard(this.b, {super.key, required this.onTap, required this.onCheckIn, required this.onCheckOut, this.selected = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      foregroundDecoration: selected
          ? BoxDecoration(border: Border.all(color: C.ink, width: 2), borderRadius: BorderRadius.circular(R.xl))
          : null,
      child: WhiteCard(
      radius: R.xl,
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CategoryTag(b),
              const SizedBox(height: Sp.xs),
              Text(b.guest, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800)),
              Text('#${b.reference}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: C.muted)),
            ]),
          ),
          StatusTag(b.status),
        ]),
        const SizedBox(height: Sp.md),
        Container(
          padding: const EdgeInsets.all(Sp.lg),
          decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(R.lg)),
          child: StayTimeline(
            inTime: timeText(b.checkIn),
            outTime: timeText(b.checkOut),
            inDate: dayText(b.checkIn),
            outDate: dayText(b.checkOut),
            slot: b.stayLabel,
            chip: C.card,
          ),
        ),
        if (b.fullDay && (b.earlyCheckIn != null || b.lateCheckOut != null)) ...[
          const SizedBox(height: Sp.sm),
          Text(fullDayExtras(b), style: TextStyle(fontSize: Fs.sm, color: C.muted, fontWeight: FontWeight.w600)),
        ],
        if (overdueText(b) != null) ...[
          const SizedBox(height: Sp.md),
          Tag(overdueText(b)!, bg: C.redSoft, fg: C.red),
        ],
        if (b.status == Status.upcoming && !b.external && !b.checkInOpen()) ...[
          const SizedBox(height: Sp.sm),
          Text(checkInOpensText(b), style: TextStyle(fontSize: Fs.sm, color: C.muted, fontWeight: FontWeight.w600)),
        ],
        const SizedBox(height: Sp.md),
        Row(children: [
          Text(inr(b.amount), style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w800)),
          const SizedBox(width: Sp.sm),
          Expanded(child: Text(b.external ? 'Added by hotel' : b.paymentStatus, style: TextStyle(fontSize: Fs.sm, color: C.muted))),
          if (b.status == Status.upcoming && !b.external && b.checkInOpen() && api.can('checkin')) PillBtn('Check in', kind: BtnKind.dark, height: 42, fontSize: Fs.md, onTap: onCheckIn),
          if (b.status == Status.checkedIn && !b.external && api.can('checkout'))
            PillBtn('Check out', kind: BtnKind.dark, height: 42, fontSize: Fs.md, onTap: onCheckOut),
        ]),
      ]),
    ),
    );
  }
}


/// Small HOURLY / DAY USE / FULL DAY label on a booking.
class CategoryTag extends StatelessWidget {
  final Booking b;
  const CategoryTag(this.b, {super.key});
  @override
  Widget build(BuildContext context) => Text(b.fullDay ? 'FULL DAY STAY' : b.dayUse ? 'DAY USE' : 'HOURLY STAY',
      style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: b.fullDay || b.dayUse ? C.ink : C.muted));
}

/// "Early check-in 10:00 AM · Late check-out 1:00 PM"
String fullDayExtras(Booking b) => [
      if (b.earlyCheckIn != null) 'Early check-in ${timeText(b.earlyCheckIn)}',
      if (b.lateCheckOut != null) 'Late check-out ${timeText(b.lateCheckOut)}',
    ].join(' · ');
