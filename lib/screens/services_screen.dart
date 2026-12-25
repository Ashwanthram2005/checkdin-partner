import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';
import 'pricing.dart';

const deactivationWarning =
    'Deactivating this service will stop new bookings for this category. Your existing confirmed reservations will remain active and must be honoured.';

const _services = {
  'hourly': ('Hourly Stay', '3, 6 and 9-hour slots'),
  'dayuse': ('Day Use', '9 AM to 9 PM, or 9 PM to 9 AM'),
  'fullday': ('Full Day Stay', 'Overnight, with your check-in and check-out times'),
};

/// Hourly Stay, Day Use and Full Day Stay: the same switches as Settings on the partner website. They work at once.
class ServicesScreen extends StatelessWidget {
  const ServicesScreen({super.key});

  @override
  Widget build(BuildContext context) => Loader<Map<String, dynamic>>(
        title: 'Services',
        load: () => getMap('/api/partner/services'),
        builder: (context, d, reload) {
          final state = {
            for (final s in [...asList(d['services'] ?? const <Object>[]), asMap(d['dayUse'])]) '${s['service']}': s,
          };
          return [
            note('The booking types your hotel offers on Checkdin. Turning one off stops new bookings of that type only.'),
            for (final e in _services.entries) ...[
              _ServiceCard(
                name: e.value.$1,
                detail: e.value.$2,
                active: state[e.key]?['enabled'] == true,
                needsPrice: state[e.key]?['needsPrice'] == true,
                onTap: (on) => on ? _turnOn(context, e.key, reload) : _turnOff(context, e.key, e.value.$1, reload),
              ),
              gap(),
            ],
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

  Future<void> _set(String service, bool on) => put('/api/partner/services', {'service': service, 'enabled': on, if (!on) 'acknowledge': true});

  Future<void> _turnOn(BuildContext context, String service, Future<void> Function() reload) async {
    var needsPrice = false;
    await attempt(context, () async {
      try {
        await _set(service, true);
      } on ApiError catch (e) {
        needsPrice = e.code == 'PRICE_REQUIRED';
        rethrow;
      }
    }, done: 'Service turned on');
    if (needsPrice && context.mounted) await open(context, const PricingScreen());
    await reload();
  }

  Future<void> _turnOff(BuildContext context, String service, String name, Future<void> Function() reload) async {
    var upcoming = 0;
    if (!await attempt(context, () async => upcoming = int.tryParse('${(await getMap('/api/partner/services/impact?service=$service'))['count']}') ?? 0)) return;
    if (!context.mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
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
    if (go != true || !context.mounted) return;
    if (await attempt(context, () => _set(service, false), done: 'Service turned off')) await reload();
  }
}

class _ServiceCard extends StatelessWidget {
  final String name, detail;
  final bool active, needsPrice;
  final ValueChanged<bool> onTap;
  const _ServiceCard({required this.name, required this.detail, required this.active, required this.needsPrice, required this.onTap});

  @override
  Widget build(BuildContext context) => WhiteCard(
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w800)),
              Text(detail, style: TextStyle(fontSize: Fs.sm, color: C.muted)),
              const SizedBox(height: Sp.sm),
              Tag(active ? '● Active' : '○ Inactive', bg: active ? C.limeBg : C.bg, fg: active ? C.ink : C.muted),
              if (needsPrice) ...[
                const SizedBox(height: Sp.sm),
                Text('Set a price so guests can book it.', style: TextStyle(fontSize: Fs.sm, color: C.red)),
              ],
            ]),
          ),
          if (api.can('pricing'))
            PillBtn(active ? 'Turn off' : 'Turn on',
                kind: active ? BtnKind.outline : BtnKind.dark, height: 42, fontSize: Fs.md, onTap: () => onTap(!active)),
        ]),
      );
}
