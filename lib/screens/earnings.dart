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
    if (!api.can('finance')) {
      return SafeArea(child: Center(child: empty('Your role cannot view earnings', Icons.lock_outline_rounded)));
    }
    return Loader<(List<Booking>, dynamic, Map<String, dynamic>, Map<String, dynamic>)>(
      title: 'Earnings',
      back: false,
      load: () async {
        final dash = await getMap('/api/partner/dashboard').catchError((Object _) => <String, dynamic>{});
        return (await getBookings(), await api.request('/api/partner/payouts'), await getSettings(), dash);
      },
      builder: (context, d, reload) {
        final now = DateTime.now();
        final month = d.$1.where((b) => earned(b) && b.checkIn?.year == now.year && b.checkIn?.month == now.month);
        final estimate = month.fold<double>(0, (t, b) => t + hotelShare(b));
        final payouts = [for (final r in asList(d.$2)) Payout.fromJson(r)];
        final summary = Summary.from(asMap(d.$4), d.$2 is Map ? asMap(d.$2) : const <String, dynamic>{}, payouts, now);
        final bank = asMap(d.$3['banking']);
        Widget card(String label, String value) => Expanded(
              child: WhiteCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: TextStyle(fontSize: Fs.sm, color: C.muted)),
                  Text(value, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800)),
                ]),
              ),
            );
        return [
          WhiteCard(
            color: C.inkBg,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(summary.month == null ? 'THIS MONTH (ESTIMATE)' : 'THIS MONTH',
                  style: TextStyle(fontSize: Fs.xs, letterSpacing: 1.1, color: C.faint)),
              Text(inr(summary.month ?? estimate), style: TextStyle(fontSize: Fs.display, fontWeight: FontWeight.w800, color: C.lime)),
              Text('${month.length} stays · Checkdin fee $commissionPct%', style: TextStyle(color: C.white)),
            ]),
          ),
          gap(),
          Row(children: [
            card('Today', summary.today == null ? '—' : inr(summary.today!)),
            const SizedBox(width: Sp.sm),
            card('Available', inr(summary.available)),
          ]),
          gap(Sp.sm),
          Row(children: [
            card('In transit', inr(summary.inTransit)),
            const SizedBox(width: Sp.sm),
            card('Paid this month', inr(summary.paidThisMonth)),
          ]),
          if (summary.month == null) ...[gap(), note('The month total is worked out in the app from your stays. Payouts below are the official record.')],
          gap(),
          WhiteCard(
            child: Column(children: [
              infoRow('Bank', '${bank['bankName'] ?? '—'} ••${bank['accountLast4'] ?? ''}'),
              infoRow('Bank status', '${bank['status'] ?? '—'}'),
            ]),
          ),
          gap(),
          if (api.isOwner)
            PillBtn('Request payout', kind: BtnKind.dark, expand: true, onTap: () => _payout(context, reload))
          else
            note('Only the property owner can request a payout.'),
          for (final stage in PayoutStage.values) ...[
            SectionLabel(stage.label),
            if (!payouts.any((p) => p.stage == stage)) note('None'),
            for (final p in payouts.where((p) => p.stage == stage))
              tile(Icons.payments_rounded, inr(p.amount),
                  sub: [p.label, if (p.date != null) dateLabel(p.date!), if (p.utr.isNotEmpty) 'UTR ${p.utr}'].join(' · ')),
          ],
        ];
      },
    );
  }
}

enum PayoutStage {
  requested('Requested'),
  processing('In process'),
  paid('Paid');

  final String label;
  const PayoutStage(this.label);
}

PayoutStage stageOf(String raw) {
  final t = raw.toLowerCase();
  if (t.contains('paid') || t.contains('settled') || t.contains('complete') || t.contains('success')) return PayoutStage.paid;
  if (t.contains('process') || t.contains('transit') || t.contains('approved') || t.contains('initiated')) return PayoutStage.processing;
  return PayoutStage.requested;
}

double _n(Object? v) => double.tryParse('${v ?? ''}') ?? 0;
double? _maybe(Map<String, dynamic> m, List<String> keys) {
  for (final k in keys) {
    if (m[k] != null && double.tryParse('${m[k]}') != null) return double.parse('${m[k]}');
  }
  return null;
}

class Payout {
  final String label, utr;
  final double amount;
  final PayoutStage stage;
  final DateTime? date;
  const Payout({required this.label, required this.utr, required this.amount, required this.stage, this.date});
  factory Payout.fromJson(Map<String, dynamic> r) => Payout(
        label: '${r['period'] ?? r['reference'] ?? r['id'] ?? 'Payout'}',
        utr: '${r['utr'] ?? ''}',
        amount: _n(r['net'] ?? r['amount'] ?? r['net_amount']),
        stage: stageOf('${r['stage'] ?? r['status'] ?? ''}'),
        date: DateTime.tryParse('${r['paid_at'] ?? r['requested_at'] ?? r['created_at'] ?? ''}')?.toLocal(),
      );
}

/// Money cards: server numbers when it sends them, otherwise worked out from the payout list.
class Summary {
  final double? today, month;
  final double available, inTransit, paidThisMonth;
  const Summary({this.today, this.month, required this.available, required this.inTransit, required this.paidThisMonth});

  factory Summary.from(Map<String, dynamic> dash, Map<String, dynamic> payoutsRaw, List<Payout> payouts, DateTime now) {
    final all = {...dash, ...payoutsRaw};
    double sum(bool Function(Payout) f) => payouts.where(f).fold(0, (t, p) => t + p.amount);
    return Summary(
      today: _maybe(all, ['today_revenue', 'revenue_today', 'todayRevenue']),
      month: _maybe(all, ['month_revenue', 'monthly_revenue', 'revenue_month', 'monthRevenue']),
      available: _maybe(all, ['available_balance', 'availableBalance', 'balance']) ?? 0,
      inTransit: _maybe(all, ['in_transit', 'pending_payout', 'pendingPayout', 'inTransit']) ??
          sum((p) => p.stage != PayoutStage.paid),
      paidThisMonth: _maybe(all, ['paid_this_month', 'paidThisMonth']) ??
          sum((p) => p.stage == PayoutStage.paid && p.date?.year == now.year && p.date?.month == now.month),
    );
  }
}
