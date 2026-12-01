import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'earnings.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  int _range = 0;

  @override
  Widget build(BuildContext context) => Loader<List<Booking>>(
        title: 'Reports',
        load: getBookings,
        builder: (context, all, _) {
          final days = _range == 0 ? 7 : 30;
          final now = DateTime.now();
          final from = DateTime(now.year, now.month, now.day - days + 1);
          final to = DateTime(now.year, now.month, now.day + 1);
          final rows = all.where((b) => b.checkIn != null && !b.checkIn!.isBefore(from) && b.checkIn!.isBefore(to)).toList();
          final stays = rows.where(earned).toList();
          final value = stays.fold<double>(0, (t, b) => t + hotelShare(b));
          final lengths = <String, int>{};
          for (final b in stays) {
            lengths[b.stayLabel] = (lengths[b.stayLabel] ?? 0) + 1;
          }
          return [
            SegmentPill(options: const ['7 days', '30 days'], selected: _range, onChanged: (i) => setState(() => _range = i)),
            gap(Sp.lg),
            WhiteCard(
              child: Column(children: [
                infoRow('Bookings', '${rows.length}'),
                infoRow('Stays (checked in or completed)', '${stays.length}'),
                infoRow('Cancelled', '${rows.where((b) => b.status == Status.cancelled).length}'),
                infoRow('No shows', '${rows.where((b) => b.status == Status.noShow).length}'),
                infoRow('Earnings (estimate)', inr(value)),
                infoRow('Average per stay', inr(stays.isEmpty ? 0 : value / stays.length)),
              ]),
            ),
            const SectionLabel('Stay lengths'),
            if (lengths.isEmpty) empty('No stays in this period', Icons.bar_chart_rounded),
            for (final e in lengths.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.md),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  infoRow(e.key, '${e.value}'),
                  LinearProgressIndicator(value: e.value / stays.length, minHeight: 8, color: C.ink, backgroundColor: C.track),
                ]),
              ),
          ];
        },
      );
}
