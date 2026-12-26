import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../widgets.dart';
import 'booking_detail.dart';
import 'extensions.dart';
import 'reviews.dart';

/// The server has no notifications list, so this is built from recent activity.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  Future<List<(DateTime, IconData, String, String, Widget)>> _load() async {
    final out = <(DateTime, IconData, String, String, Widget)>[];
    for (final b in await getBookings()) {
      if (b.status == Status.awaitingPayment) continue; // not a booking until the guest has paid
      final at = b.createdAt;
      if (at != null) {
        final cancelled = b.status == Status.cancelled;
        out.add((at, cancelled ? Icons.event_busy_rounded : Icons.event_available_rounded,
            cancelled ? 'Booking cancelled' : 'New booking', '${b.guest} · ${b.stayLabel} · #${b.reference}', BookingDetailScreen(b)));
      }
      final e = b.extension;
      if (e?.requestedAt != null) {
        out.add((e!.requestedAt!, Icons.more_time_rounded, 'Extension request', '${b.guest} · +${e.hours} h · ${e.label}', const ExtensionsScreen()));
      }
    }
    for (final r in await getList('/api/partner/reviews')) {
      final at = DateTime.tryParse('${r['created_at']}')?.toLocal();
      if (at != null) out.add((at, Icons.star_rounded, 'New review', '${r['customer_name'] ?? 'Guest'} · ${r['rating']}★', const ReviewsScreen()));
    }
    out.sort((a, b) => b.$1.compareTo(a.$1));
    return out.take(50).toList();
  }

  @override
  Widget build(BuildContext context) => Loader<List<(DateTime, IconData, String, String, Widget)>>(
        title: 'Notifications',
        load: _load,
        builder: (context, items, _) => [
          note('Shown while the app is open. Alerts for a closed app need server support.'),
          if (items.isEmpty) empty('Nothing yet', Icons.notifications_none_rounded),
          for (final n in items) tile(n.$2, n.$3, sub: '${n.$4}\n${dayText(n.$1)}, ${timeText(n.$1)}', onTap: () => open(context, n.$5)),
        ],
      );
}
