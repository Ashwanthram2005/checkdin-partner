import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

double _n(Object? v) => double.tryParse('${v ?? ''}') ?? 0;
DateTime? _d(Object? v) => DateTime.tryParse('${v ?? ''}')?.toLocal();
String _day(Object? v) => _d(v) == null ? '—' : dateLabel(_d(v)!);

/// What a payout row means, and the day it will be sent when the server knows it.
String payoutNote(Map<String, dynamic> row, Map<String, dynamic> weeklyDates) => switch ('${row['transferStatus']}') {
      'RELEASED' => 'Sent to your bank',
      'HELD' => weeklyDates[row['reference']] == null ? 'Held until the stay ends' : 'To be sent on ${_day(weeklyDates[row['reference']])}',
      'PENDING_ACCOUNT' => 'Bank account not linked yet',
      'FAILED' => 'Transfer failed. Checkdin will send it again.',
      _ => 'Pending',
    };

/// Money, exactly as the server counts it. The app works nothing out by itself.
class EarningsScreen extends StatelessWidget {
  const EarningsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (!api.can('finance')) {
      return SafeArea(child: Center(child: empty('Your role cannot view earnings', Icons.lock_outline_rounded)));
    }
    return Loader<(Map<String, dynamic>, Map<String, dynamic>)>(
      title: 'Earnings',
      back: false,
      load: () async => (await getMap('/api/partner/revenue'), api.isOwner ? await getSettings() : <String, dynamic>{}),
      builder: (context, d, reload) {
        final summary = asMap(d.$1['summary']), p = asMap(d.$1['payouts']);
        final weekly = p['weekly'] is Map ? asMap(p['weekly']) : null;
        final ext = asMap(p['extensionTransfers']), cancelled = asMap(p['cancellationShare']), fee = asMap(p['bookingFee']);
        final bank = asMap(d.$2['banking']);
        final rows = p['rows'] is List ? asList(p['rows']) : const <Map<String, dynamic>>[];
        final weeks = weekly?['payouts'] is List ? asList(weekly!['payouts']) : const <Map<String, dynamic>>[];
        final waiting = _n(p['waiting']);
        final extWaiting = _n(ext['waiting']) + _n(ext['held']);
        Widget card(String label, double value) => Expanded(
              child: WhiteCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: TextStyle(fontSize: Fs.sm, color: C.muted)),
                  Text(inr(value), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800)),
                ]),
              ),
            );
        return [
          WhiteCard(
            color: C.inkBg,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('STILL TO BE PAID TO YOU', style: TextStyle(fontSize: Fs.xs, letterSpacing: 1.1, color: C.faint)),
              Text(inr(_n(p['pending'])), style: TextStyle(fontSize: Fs.display, fontWeight: FontWeight.w800, color: C.lime)),
              Text(
                  weekly == null
                      ? 'Sent to your bank after each guest checks out.'
                      : 'Sent every Wednesday, for stays that ended Monday to Sunday of the week before. On a bank holiday, the next working day.',
                  style: TextStyle(color: C.white, height: 1.4)),
            ]),
          ),
          gap(),
          Row(children: [card('Sales today', _n(summary['today'])), const SizedBox(width: Sp.sm), card('Sales this month', _n(summary['month']))]),
          gap(Sp.sm),
          Row(children: [
            card(weekly == null ? 'On hold until check-out' : 'On hold until payout day', _n(p['held'])),
            const SizedBox(width: Sp.sm),
            card('Paid this month', _n(p['releasedThisMonth'])),
          ]),
          if (waiting > 0) ...[
            gap(),
            WhiteCard(
              color: C.redSoft,
              child: Text(
                  '${inr(waiting)} could not be sent (bank account not linked yet, or the transfer failed). Checkdin sends it once that is fixed. If it stays here, contact Support.',
                  style: TextStyle(color: C.red, height: 1.4)),
            ),
          ],
          if (weekly != null) ...[
            const SectionLabel('Next payouts'),
            if (_n(weekly['late']) > 0) note('${inr(_n(weekly['late']))} from earlier weeks is being sent now.'),
            for (final w in weeks)
              tile(Icons.event_rounded, _day(w['date']),
                  sub: 'Stays that ended ${_day(w['from'])} to ${_day(w['to'])}',
                  trailing: Text('${inr(_n(w['amount']))}${w['open'] == true ? ' so far' : ''}',
                      style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w800))),
            note('Your bank may show the money on the next working day.'),
          ],
          if (extWaiting + _n(ext['released']) + _n(cancelled['waiting']) + _n(cancelled['paid']) > 0) ...[
            const SectionLabel('Also yours'),
            WhiteCard(
              child: Column(children: [
                if (extWaiting + _n(ext['released']) > 0)
                  infoRow('Stay extensions', '${inr(extWaiting)} to be paid · ${inr(_n(ext['released']))} paid'),
                if (_n(cancelled['waiting']) + _n(cancelled['paid']) > 0)
                  infoRow('Bookings cancelled by guests', '${inr(_n(cancelled['waiting']))} to be paid · ${inr(_n(cancelled['paid']))} paid'),
              ]),
            ),
          ],
          if (fee['fees'] is List) ...[const SectionLabel('Checkdin booking fee'), _FeeCard(fee)],
          if (api.isOwner) ...[
            const SectionLabel('Bank account'),
            WhiteCard(
              child: Column(children: [
                infoRow('Bank', '${bank['bankName'] ?? '—'} ••${bank['accountLast4'] ?? ''}'),
                infoRow('Status', '${bank['status'] ?? '—'}'),
              ]),
            ),
          ],
          const SectionLabel('Payout history'),
          if (rows.isEmpty) note('Nothing yet'),
          for (final r in rows)
            tile(Icons.payments_rounded, inr(_n(r['amount'])),
                sub: '#${r['reference']} · Stay on ${_day(r['date'])}\n${payoutNote(r, asMap(weekly?['dates']))}'),
        ];
      },
    );
  }
}

/// The fixed fee per booking. The server says if it applies yet; the same words as the partner website.
class _FeeCard extends StatelessWidget {
  final Map<String, dynamic> fee;
  const _FeeCard(this.fee);

  @override
  Widget build(BuildContext context) {
    return WhiteCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        note(switch (fee['state']) {
          'active' => 'Taken from your payout after the stay, once per booking. You never pay it yourself.',
          'announced' => 'Starts on ${_day(fee['startsOn'])}. Bookings made before that day carry no fee.',
          'waiting' => 'Not charged yet, because it has not been accepted.',
          _ => 'Checkdin charges your hotel no booking fee yet. We tell you at least 15 days before it starts.',
        }),
        if (fee['canAccept'] == true) note('The owner can accept this fee on the partner website, under Payouts.'),
        for (final f in asList(fee['fees'])) infoRow('${f['label']}', '${inr(_n(f['fee']))} + ${fee['gstPercent']}% GST'),
        gap(Sp.xs),
        note('No fee on cancelled bookings, stays you add yourself or stay extensions.'),
      ]),
    );
  }
}
