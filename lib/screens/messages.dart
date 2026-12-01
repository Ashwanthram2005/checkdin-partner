import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

/// Opens WhatsApp, SMS or the dialler. Checkdin itself does not send these.
class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key});

  void _contact(BuildContext context, Booking b, String hotel) {
    final first = b.guest.split(' ').first;
    final templates = {
      'Welcome': 'Hi $first, welcome to $hotel! We are ready for your stay.',
      'Arrival': 'Hi $first, your ${b.stayLabel} stay at $hotel starts at ${timeText(b.checkIn)}. Please carry a valid ID.',
      'Check-out': 'Hi $first, a reminder that your check-out from $hotel is at ${timeText(b.checkOut)}.',
      'Thank you': 'Hi $first, thank you for staying at $hotel. We would love your review on the Checkdin app.',
    };
    final digits = b.phone.replaceAll(RegExp(r'\D'), '');
    final intl = digits.length == 10 ? '91$digits' : digits;
    Future<void> go(Uri uri) async {
      var ok = false;
      try {
        ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
      if (!ok && context.mounted) toast(context, 'No app on this phone can open that');
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BottomBar(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(b.guest, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800)),
          gap(),
          for (final t in templates.entries)
            tile(Icons.chat_rounded, t.key,
                sub: t.value, onTap: () => go(Uri.parse('https://wa.me/$intl?text=${Uri.encodeComponent(t.value)}'))),
          Row(children: [
            Expanded(child: PillBtn('SMS', kind: BtnKind.outline, onTap: () => go(Uri(scheme: 'sms', path: b.phone)))),
            const SizedBox(width: Sp.md),
            Expanded(child: PillBtn('Call', kind: BtnKind.dark, onTap: () => go(Uri(scheme: 'tel', path: b.phone)))),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Loader<(List<Booking>, Map<String, dynamic>)>(
        title: 'Message guests',
        load: () async => (await getBookings(), await getSettings()),
        builder: (context, d, _) {
          final guests = d.$1.where((b) => b.status == Status.checkedIn || b.status == Status.upcoming).toList();
          return [
            note('Tap a guest, then pick a message. It opens in WhatsApp for you to send.'),
            if (guests.isEmpty) empty('No current or upcoming guests', Icons.chat_rounded),
            for (final b in guests)
              tile(Icons.person_outline_rounded, b.guest,
                  sub: b.phone.isEmpty ? 'No phone number' : '${b.status.label} · ${dayText(b.checkIn)}',
                  onTap: b.phone.isEmpty ? null : () => _contact(context, b, '${d.$2['name'] ?? 'our hotel'}')),
          ];
        },
      );
}
