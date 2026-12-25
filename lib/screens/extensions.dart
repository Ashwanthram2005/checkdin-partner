import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

/// The same reasons as the partner website.
const extensionReasons = ['Capacity Unavailable', 'Housekeeping Requirement', 'Operational Constraints', 'Hotel Policy', 'Other'];

class ExtensionsScreen extends StatefulWidget {
  const ExtensionsScreen({super.key});
  @override
  State<ExtensionsScreen> createState() => _ExtensionsScreenState();
}

class _ExtensionsScreenState extends State<ExtensionsScreen> {
  final _loader = GlobalKey<LoaderState<List<Booking>>>();
  Timer? _tick, _poll;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _loader.currentState?.reload());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _answer(Booking b, bool approve) async {
    if (_busy) return;
    String? reason;
    if (!approve) {
      reason = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Why decline?'),
          children: [for (final r in extensionReasons) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, r), child: Text(r))],
        ),
      );
      if (reason == null || !mounted) return;
    }
    _busy = true;
    var guestPays = false;
    final ok = await attempt(context, () async {
      if (approve) {
        guestPays = (await approveExtension(b.id))['payment_required'] == true;
      } else {
        await rejectExtension(b.id, reason!);
      }
    });
    if (ok && mounted) {
      toast(context, !approve ? 'Extension declined' : guestPays ? 'Approved. The check-out moves once the guest pays.' : 'Extension approved');
    }
    _busy = false;
    await _loader.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Loader<List<Booking>>(
      key: _loader,
      title: 'Extension requests',
      load: getExtensions,
      builder: (context, all, reload) {
        if (all.isEmpty) return [empty('No extension requests', Icons.more_time_rounded)];
        final sorted = [...all]..sort((a, b) => (a.extension!.pending ? 0 : 1) - (b.extension!.pending ? 0 : 1));
        return [
          note('You have 5 minutes to answer. No answer counts as a no, and the guest is not charged.'),
          for (final b in sorted)
            Padding(
              padding: const EdgeInsets.only(bottom: Sp.md),
              child: WhiteCard(
                child: Builder(builder: (context) {
                  final e = b.extension!;
                  final left = e.timeLeft;
                  final late = left != null && left.isNegative;
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(b.guest, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800))),
                      Tag(e.pending && late ? 'Time over' : e.label),
                    ]),
                    gap(Sp.xs),
                    Text('+${e.hours} h · ${inr(e.amount)}${e.newCheckOut == null ? '' : ' · new check-out ${dayText(e.newCheckOut)}, ${timeText(e.newCheckOut)}'}', style: TextStyle(color: C.muted)),
                    if (e.pending && !late) ...[
                      gap(),
                      if (left != null)
                        Text('${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')} left to answer',
                            style: TextStyle(color: C.red, fontWeight: FontWeight.w800)),
                      gap(),
                      if (api.can('accept') || api.can('reject'))
                        Row(children: [
                          if (api.can('reject'))
                            Expanded(child: PillBtn('Decline', kind: BtnKind.outline, height: 46, onTap: () => _answer(b, false))),
                          if (api.can('accept') && api.can('reject')) const SizedBox(width: Sp.md),
                          if (api.can('accept'))
                            Expanded(child: PillBtn('Approve', kind: BtnKind.dark, height: 46, onTap: () => _answer(b, true))),
                        ]),
                    ],
                  ]);
                }),
              ),
            ),
        ];
      },
    );
  }
}
