import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'booking_detail.dart';
import 'checkin_sheet.dart';
import 'checkout_sheet.dart';

const _tabs = <String, Set<Status>>{
  'Upcoming': {Status.upcoming},
  'In house': {Status.checkedIn},
  'Completed': {Status.completed},
  'Closed': {Status.cancelled, Status.expired, Status.noShow},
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
      if (!mounted) return;
      setState(() {
        _all = list;
        _error = null;
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not read the bookings.');
    }
  }

  List<Booking> get _rows {
    final q = _query.trim().toLowerCase();
    final rows = (_all ?? const <Booking>[])
        // A search looks through every tab.
        .where((b) => q.isEmpty
            ? _tabs[_tab]!.contains(b.status)
            : b.guest.toLowerCase().contains(q) || b.reference.toLowerCase().contains(q) || b.phone.contains(q))
        .toList();
    final soonestFirst = _tab == 'Upcoming' || _tab == 'In house';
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
        for (final b in _all ?? const <Booking>[]) {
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
                hintText: 'Search guest, reference or phone',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: C.card,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(R.pill), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: Sp.md),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final e in _tabs.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: Sp.sm),
                    child: ChoiceChip(
                      label: Text('${e.key}  ${(_all ?? const <Booking>[]).where((b) => e.value.contains(b.status)).length}'),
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

class StatusTag extends StatelessWidget {
  final Status status;
  const StatusTag(this.status, {super.key});
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      Status.upcoming => (C.limeBg, C.ink),
      Status.checkedIn => (C.inkBg, C.lime),
      Status.completed => (C.bg, C.muted),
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
              Text(b.guest, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800)),
              Text('#${b.reference}', style: TextStyle(fontSize: Fs.sm, color: C.muted)),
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
        if (overdueText(b) != null) ...[
          const SizedBox(height: Sp.md),
          Tag(overdueText(b)!, bg: C.redSoft, fg: C.red),
        ],
        const SizedBox(height: Sp.md),
        Row(children: [
          Text(inr(b.amount), style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w800)),
          const SizedBox(width: Sp.sm),
          Expanded(child: Text(b.paymentStatus, style: TextStyle(fontSize: Fs.sm, color: C.muted))),
          if (b.status == Status.upcoming && api.can('checkin')) PillBtn('Check in', kind: BtnKind.dark, height: 42, fontSize: Fs.md, onTap: onCheckIn),
          if (b.status == Status.checkedIn && api.can('checkout'))
            PillBtn('Check out', kind: BtnKind.dark, height: 42, fontSize: Fs.md, onTap: onCheckOut),
        ]),
      ]),
    ),
    );
  }
}
