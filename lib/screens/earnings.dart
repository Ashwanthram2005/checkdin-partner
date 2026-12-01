import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

/// Checkdin takes nothing from hotels for the first 12 months, then 10%.
/// Change this when a hotel's first year ends (the server does not send it yet).
const commissionPct = 0;

/// Stay value of one booking, plus any approved extension.
double hotelShare(Booking b) =>
    (b.base + (b.extension?.status == 'Approved' ? b.extension!.amount : 0)) * (100 - commissionPct) / 100;

bool earned(Booking b) => b.status == Status.checkedIn || b.status == Status.completed;

class EarningsScreen extends StatelessWidget {
  const EarningsScreen({super.key});

  Future<void> _payout(BuildContext context, Future<void> Function() reload) async {
    if (!await attempt(context, () => post('/api/partner/otp/send', {'purpose': 'payout'}), done: 'Code sent')) return;
    if (!context.mounted) return;
    var code = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enter the 6-digit code'),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          onChanged: (v) => code = v,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Request payout')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await attempt(context, () async {
      final v = await post('/api/partner/otp/verify', {'purpose': 'payout', 'code': code});
      if (v['challengeToken'] == null) throw const ApiError('Verification failed. Please try again.');
      await post('/api/partner/payouts/request', {'challengeToken': v['challengeToken']});
    }, done: 'Payout requested');
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    if (!api.can('finance') && !api.can('reports')) {
      return SafeArea(child: Center(child: empty('Your role cannot view earnings', Icons.lock_outline_rounded)));
    }
    return Loader<(List<Booking>, List<Map<String, dynamic>>, Map<String, dynamic>)>(
      title: 'Earnings',
      back: false,
      load: () async => (await getBookings(), await getList('/api/partner/payouts'), await getSettings()),
      builder: (context, d, reload) {
        final now = DateTime.now();
        final month = d.$1.where((b) => earned(b) && b.checkIn?.year == now.year && b.checkIn?.month == now.month);
        final total = month.fold<double>(0, (t, b) => t + hotelShare(b));
        final all = d.$1.where(earned).fold<double>(0, (t, b) => t + hotelShare(b));
        final bank = asMap(d.$3['banking']);
        return [
          WhiteCard(
            color: C.inkBg,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('THIS MONTH (ESTIMATE)', style: TextStyle(fontSize: Fs.xs, letterSpacing: 1.1, color: C.faint)),
              Text(inr(total), style: TextStyle(fontSize: Fs.display, fontWeight: FontWeight.w800, color: C.lime)),
              Text('${month.length} stays · Checkdin commission $commissionPct%', style: TextStyle(color: C.white)),
            ]),
          ),
          gap(),
          note('Worked out in the app from stay prices before GST. The payout list below is the official record.'),
          WhiteCard(
            child: Column(children: [
              infoRow('All stays so far', inr(all)),
              infoRow('Bank', '${bank['bankName'] ?? '—'} ••${bank['accountLast4'] ?? ''}'),
              infoRow('Bank status', '${bank['status'] ?? '—'}'),
            ]),
          ),
          gap(),
          if (api.isOwner)
            PillBtn('Request payout', kind: BtnKind.dark, expand: true, onTap: () => _payout(context, reload))
          else
            note('Only the property owner can request a payout.'),
          const SectionLabel('Payouts'),
          if (d.$2.isEmpty) empty('No payouts yet', Icons.payments_rounded),
          for (final p in d.$2)
            tile(Icons.payments_rounded, inr(num.tryParse('${p['net'] ?? p['amount'] ?? p['net_amount'] ?? 0}') ?? 0),
                sub: '${p['period'] ?? p['reference'] ?? p['id'] ?? ''}', trailing: Tag('${p['status'] ?? ''}')),
        ];
      },
    );
  }
}
