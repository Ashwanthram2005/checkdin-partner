import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../services.dart';
import '../theme.dart';
import '../widgets.dart';
import 'pricing.dart';

const deactivationWarning =
    'Deactivating this service will stop new bookings for this category. Your existing confirmed reservations will remain active and must be honoured.';

/// Hourly Stay, Day Use and Full Day Stay: on or off for this hotel. Saves straight to the pricing switches.
class ServicesScreen extends StatelessWidget {
  const ServicesScreen({super.key});

  @override
  Widget build(BuildContext context) => Loader<(Map<String, dynamic>, List<Booking>)>(
        title: 'Services',
        load: () async => (await getMap('/api/partner/pricing'), await getBookings()),
        builder: (context, d, reload) {
          final offered = Offered.fromPricing(d.$1);
          final upcoming = d.$2.where((b) => b.status == Status.upcoming || b.status == Status.checkedIn);
          return [
            note('The booking types your hotel offers on Checkdin. Turning one off stops new bookings of that type only.'),
            _ServiceCard(
              name: 'Hourly Stay',
              detail: '3, 6 and 9-hour slots',
              active: offered.hourly,
              upcoming: upcoming.where(Category.hourly.matches).length,
              onChange: (on) => _set(context, d.$1, Offered.hourlyKeys, on, reload),
            ),
            gap(),
            _ServiceCard(
              name: 'Day Use',
              detail: '9 AM to 9 PM, or 9 PM to 9 AM',
              active: offered.dayUse,
              upcoming: upcoming.where((b) => b.dayUse).length,
              onChange: (on) => _set(context, d.$1, const [Offered.dayUseKeys], on, reload),
            ),
            gap(),
            _ServiceCard(
              name: 'Full Day Stay',
              detail: 'Overnight, with your check-in and check-out times',
              active: offered.fullDay,
              upcoming: upcoming.where((b) => b.fullDay).length,
              onChange: (on) => _set(context, d.$1, const [Offered.fullDayKeys], on, reload),
            ),
            gap(),
            if (api.can('pricing'))
              tile(Icons.sell_rounded, 'Prices and single slots', sub: 'Change prices, or turn one slot on or off', onTap: () async {
                await open(context, const PricingScreen());
                reload();
              })
            else
              note('Only the owner or a manager can change services.'),
          ];
        },
      );

  Future<void> _set(BuildContext context, Map<String, dynamic> pricing, List<(String, String)> keys, bool on,
      Future<void> Function() reload) async {
    final priced = keys.where((k) => (num.tryParse('${pricing[k.$1] ?? 0}') ?? 0) > 0).toList();
    if (on && priced.isEmpty) {
      toast(context, 'Set a price first, then turn it on');
      await open(context, const PricingScreen());
      return reload();
    }
    final body = {
      ...pricing,
      for (final k in keys) k.$2: on && priced.contains(k),
    };
    final ok = await attempt(context, () => put('/api/partner/pricing', body), done: on ? 'Service turned on' : 'Service turned off');
    if (ok) await reload();
  }
}

class _ServiceCard extends StatelessWidget {
  final String name, detail;
  final bool active;
  final int upcoming;
  final ValueChanged<bool> onChange;
  const _ServiceCard({required this.name, required this.detail, required this.active, required this.upcoming, required this.onChange});

  Future<void> _turnOff(BuildContext context) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Turn off $name?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text(deactivationWarning),
          const SizedBox(height: Sp.md),
          Text(
            upcoming == 0
                ? 'You have no upcoming $name bookings.'
                : '$upcoming upcoming $name ${upcoming == 1 ? 'booking' : 'bookings'} will still go ahead.',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Continue', style: TextStyle(color: C.red))),
        ],
      ),
    );
    if (go == true) onChange(false);
  }

  @override
  Widget build(BuildContext context) => WhiteCard(
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w800)),
              Text(detail, style: TextStyle(fontSize: Fs.sm, color: C.muted)),
              const SizedBox(height: Sp.sm),
              Row(children: [
                Tag(active ? '● Active' : '○ Inactive', bg: active ? C.limeBg : C.bg, fg: active ? C.ink : C.muted),
                if (upcoming > 0) ...[
                  const SizedBox(width: Sp.sm),
                  Flexible(child: Text('$upcoming upcoming', style: TextStyle(fontSize: Fs.sm, color: C.muted))),
                ],
              ]),
            ]),
          ),
          if (api.can('pricing'))
            PillBtn(active ? 'Turn off' : 'Turn on',
                kind: active ? BtnKind.outline : BtnKind.dark,
                height: 42,
                fontSize: Fs.md,
                onTap: () => active ? _turnOff(context) : onChange(true)),
        ]),
      );
}
