import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../theme.dart';
import 'bookings.dart';
import 'checkin_sheet.dart';
import 'checkout_sheet.dart';

class BookingDetailScreen extends StatelessWidget {
  final Booking b;
  const BookingDetailScreen(this.b, {super.key});

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.xs),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: Fs.md, color: C.muted))),
          Text(value, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final canCheckOut = b.status == Status.checkedIn && (api.can('checkout') || api.can('bookings'));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(padding: const EdgeInsets.all(Sp.xl), children: [
          const TitleBar(title: 'Booking details'),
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
              _row('Guests', '${b.guests}'),
              _row('Rooms', '${b.rooms}'),
              if (b.phone.isNotEmpty) _row('Phone', b.phone),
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
          const SectionLabel('Payment'),
          WhiteCard(
            child: Column(children: [
              _row('Booking amount', inr(b.amount)),
              _row('Paid online', inr(b.paid)),
              if (b.payAtHotel > 0) _row('Collect at hotel', inr(b.payAtHotel)),
              if (b.paymentStatus.isNotEmpty) _row('Status', b.paymentStatus),
            ]),
          ),
        ]),
      ),
      bottomNavigationBar: b.phone.isEmpty && b.status != Status.upcoming && !canCheckOut
          ? null
          : BottomBar(
              child: Row(children: [
                if (b.phone.isNotEmpty)
                  Expanded(
                    child: PillBtn('Call guest',
                        kind: BtnKind.outline,
                        icon: Icons.call_rounded,
                        trailingIcon: false,
                        onTap: () => launchUrl(Uri(scheme: 'tel', path: b.phone))),
                  ),
                if (b.phone.isNotEmpty && (b.status == Status.upcoming || canCheckOut)) const SizedBox(width: Sp.md),
                if (b.status == Status.upcoming)
                  Expanded(
                    child: PillBtn('Check in', kind: BtnKind.dark, onTap: () async {
                      final done = await showCheckInSheet(context, b);
                      if (done && context.mounted) Navigator.pop(context);
                    }),
                  ),
                if (canCheckOut)
                  Expanded(
                    child: PillBtn('Check out', kind: BtnKind.dark, onTap: () async {
                      final done = await showCheckOutSheet(context, b);
                      if (done && context.mounted) Navigator.pop(context);
                    }),
                  ),
              ]),
            ),
    );
  }
}
