import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

double _n(Object? v) => double.tryParse('${v ?? ''}') ?? 0;
String _key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _loader = GlobalKey<LoaderState<Map<String, dynamic>>>();
  int _range = 0;

  Future<Map<String, dynamic>> _load() {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day - (_range == 0 ? 6 : 29));
    return getMap('/api/partner/revenue?from=${_key(from)}&to=${_key(now)}');
  }

  @override
  Widget build(BuildContext context) => Loader<Map<String, dynamic>>(
        key: _loader,
        title: 'Reports',
        load: _load,
        builder: (context, r, _) {
          final totals = asMap(asMap(r['bookings'])['totals']), sum = asMap(r['summary']), rooms = asMap(r['occupancy']);
          final lengths = r['durations'] is List ? asList(r['durations']) : const <Map<String, dynamic>>[];
          final stays = lengths.fold<double>(0, (t, d) => t + _n(d['bookings']));
          return [
            SegmentPill(
                options: const ['7 days', '30 days'],
                selected: _range,
                onChanged: (i) {
                  setState(() => _range = i);
                  _loader.currentState?.reload();
                }),
            gap(Sp.lg),
            WhiteCard(
              child: Column(children: [
                infoRow('Bookings', '${_n(totals['total']).round()}'),
                infoRow('Checked Out', '${_n(totals['completed']).round()}'),
                infoRow('Cancelled', '${_n(totals['cancelled']).round()}'),
                infoRow('Sales', inr(_n(sum['rangeRevenue']))),
                infoRow('Your earnings', inr(_n(sum['rangeEarnings']))),
                infoRow('Rooms filled', '${_n(rooms['range']).round()}%'),
              ]),
            ),
            const SectionLabel('Stay lengths'),
            if (lengths.isEmpty) empty('No stays in this period', Icons.bar_chart_rounded),
            for (final d in lengths)
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.md),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  infoRow('${d['label']}', '${_n(d['bookings']).round()} · ${inr(_n(d['revenue']))}'),
                  LinearProgressIndicator(value: stays == 0 ? 0 : _n(d['bookings']) / stays, minHeight: 8, color: C.ink, backgroundColor: C.track),
                ]),
              ),
          ];
        },
      );
}
