import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'bookings.dart';
import 'checkin_sheet.dart';
import 'chat.dart';
import 'checkout_sheet.dart';

/// Asks for a reason, confirms, then cancels. Returns true when cancelled.
Future<bool> confirmCancel(BuildContext context, Booking b) async {
  final reason = await showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Why cancel this booking?'),
      children: [
        for (final r in cancelReasons.entries)
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, r.key), child: Text(r.value)),
      ],
    ),
  );
  if (reason == null || !context.mounted) return false;
  var comment = '';
  final sure = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final ready = reason != 'other' || comment.trim().length >= 3;
      return AlertDialog(
        scrollable: true,
        title: Text('Cancel ${b.guest}\'s booking?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('The guest will be told and refunded as per Checkdin\'s policy. This cannot be undone in the app.'),
          if (reason == 'other')
            TextField(
              autofocus: true,
              maxLength: 300,
              decoration: const InputDecoration(labelText: 'Write the reason'),
              onChanged: (v) => set(() => comment = v),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep booking')),
          TextButton(
            onPressed: ready ? () => Navigator.pop(ctx, true) : null,
            child: Text('Cancel booking', style: ready ? TextStyle(color: C.red) : null),
          ),
        ],
      );
    }),
  );
  if (sure != true || !context.mounted) return false;
  return attempt(context, () => cancelBooking(b.id, reason, comment: comment.trim()), done: 'Booking cancelled');
}

class BookingDetailScreen extends StatelessWidget {
  final Booking b;

  /// Set when shown beside the bookings list on desktop: called instead of closing the page.
  final VoidCallback? onDone;
  const BookingDetailScreen(this.b, {super.key, this.onDone});

  void _finish(BuildContext context) {
    if (onDone != null) {
      onDone!();
    } else {
      Navigator.pop(context);
    }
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
    final canCheckOut = b.status == Status.checkedIn && api.can('checkout');
    final canCheckIn = b.status == Status.upcoming && api.can('checkin');
    final canCall = b.phone.isNotEmpty && api.can('guests');
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(padding: const EdgeInsets.all(Sp.xl), children: [
          if (onDone == null)
            const TitleBar(title: 'Booking details')
          else
            const Text('Booking details', style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700)),
          const SizedBox(height: Sp.lg),
          WhiteCard(
            radius: R.xl,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              StatusTag(b.status),
              const SizedBox(height: Sp.md),
              Text(b.guest, style: const TextStyle(fontSize: Fs.h2, fontWeight: FontWeight.w800)),
              Text('#${b.reference}', style: TextStyle(fontSize: Fs.base, color: C.muted)),
              const SizedBox(height: Sp.lg),
              StayTimeline(
                inTime: timeText(b.checkIn),
                outTime: timeText(b.checkOut),
                inDate: dayText(b.checkIn),
                outDate: dayText(b.checkOut),
                slot: b.stayLabel,
              ),
            ]),
          ),
          const SectionLabel('Guest'),
          WhiteCard(
            child: Column(children: [
              _row('Stay type', b.fullDay ? 'Full Day Stay' : b.dayUse ? 'Day Use' : 'Hourly Stay · ${b.stayLabel}'),
              if (b.fullDay) _row('Check-in', '${dayText(b.checkIn)} ${timeText(b.checkIn)}'),
              if (b.fullDay) _row('Check-out', '${dayText(b.checkOut)} ${timeText(b.checkOut)}'),
              if (b.fullDay && b.earlyCheckIn != null) _row('Early check-in', timeText(b.earlyCheckIn)),
              if (b.fullDay && b.lateCheckOut != null) _row('Late check-out', timeText(b.lateCheckOut)),
              if (!b.fullDay) _row('Expected check-out', '${dayText(b.checkOut)} ${timeText(b.checkOut)}'),
              _row('Guests', '${b.guests}'),
              _row('Rooms', '${b.rooms}'),
              if (b.idProof.isNotEmpty && api.can('guests')) _row('ID proof', b.idProof),
              if (b.phone.isNotEmpty && api.can('guests')) _row('Phone', b.phone),
            ]),
          ),
          if (b.extension != null) ...[
            const SectionLabel('Extension'),
            WhiteCard(
              child: Column(children: [
                _row('Extra time', '+${b.extension!.hours} h'),
                _row('Charge', inr(b.extension!.amount)),
                _row('Status', b.extension!.status),
              ]),
            ),
          ],
          if (api.can('guests') && (b.status == Status.upcoming || b.status == Status.checkedIn)) ...[
            gap(),
            tile(Icons.chat_rounded, 'Message ${b.guest.split(' ').first}',
                onTap: () => open(context, ChatScreen(bookingId: b.id, guest: b.guest, phone: b.phone, checkOut: b.checkOut))),
          ],
          if (b.specialRequests.isNotEmpty) ...[
            const SectionLabel('Special requests'),
            WhiteCard(child: Text(b.specialRequests, style: const TextStyle(fontSize: Fs.md))),
          ],
          const SectionLabel('Payment'),
          WhiteCard(
            child: Column(children: [
              _row('Booking amount', inr(b.amount)),
              if (b.paymentMethod.isNotEmpty) _row('Paid by', b.paymentMethod),
              if (b.paymentStatus.isNotEmpty) _row('Status', b.paymentStatus),
            ]),
          ),
          if (b.timeline.isNotEmpty) ...[
            const SectionLabel('Timeline'),
            WhiteCard(
              child: Column(children: [
                for (final (label, at) in b.timeline) _row(label, at == null ? '—' : '${dayText(at)} ${timeText(at)}'),
              ]),
            ),
          ],
          if (b.status == Status.upcoming && api.can('reject')) ...[
            gap(Sp.lg),
            Center(
              child: TapLink('Cancel this booking', style: TextStyle(color: C.red, fontWeight: FontWeight.w700), onTap: () async {
                if (await confirmCancel(context, b) && context.mounted) _finish(context);
              }),
            ),
          ],
        ]),
      ),
      bottomNavigationBar: !canCall && !canCheckIn && !canCheckOut
          ? null
          : BottomBar(
              child: Row(children: [
                if (canCall)
                  Expanded(
                    child: PillBtn('Call guest',
                        kind: BtnKind.outline,
                        icon: Icons.call_rounded,
                        trailingIcon: false,
                        onTap: () => launchUrl(Uri(scheme: 'tel', path: b.phone))),
                  ),
                if (canCall && (canCheckIn || canCheckOut)) const SizedBox(width: Sp.md),
                if (canCheckIn)
                  Expanded(
                    child: PillBtn('Check in', kind: BtnKind.dark, onTap: () async {
                      final done = await showCheckInSheet(context, b);
                      if (done && context.mounted) _finish(context);
                    }),
                  ),
                if (canCheckOut)
                  Expanded(
                    child: PillBtn('Check out', kind: BtnKind.dark, onTap: () async {
                      final done = await showCheckOutSheet(context, b);
                      if (done && context.mounted) _finish(context);
                    }),
                  ),
              ]),
            ),
    );
  }
}
