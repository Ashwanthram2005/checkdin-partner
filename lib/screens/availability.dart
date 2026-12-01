import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

int _int(Object? v) => int.tryParse('${v ?? 0}') ?? 0;
const _week = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
String _key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Rooms offered and blocked for the next 60 days.
const availabilityDays = 60;
class AvailabilityScreen extends StatelessWidget {
  const AvailabilityScreen({super.key});

  Future<void> _edit(BuildContext context, DateTime day, int offered, int blocked, Future<void> Function() reload) async {
    var o = offered, b = blocked;
    final save = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        Widget stepper(String label, int v, void Function(int) change) => Padding(
              padding: const EdgeInsets.symmetric(vertical: Sp.sm),
              child: Row(children: [
                Expanded(child: Text(label, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700))),
                CircleBtn(icon: Icons.remove_rounded, bg: C.bg, shadow: false, onTap: () => set(() => change(v > 0 ? v - 1 : 0))),
                SizedBox(width: 56, child: Text('$v', textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.h2, fontWeight: FontWeight.w800))),
                CircleBtn(icon: Icons.add_rounded, bg: C.bg, shadow: false, onTap: () => set(() => change(v < 999 ? v + 1 : v))),
              ]),
            );
        return BottomBar(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(dateLabel(day), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800)),
            gap(),
            stepper('Rooms offered', o, (v) => o = v),
            stepper('Rooms blocked', b, (v) => b = v),
            if (b > o) Text('Blocked cannot be more than offered.', style: TextStyle(color: C.red)),
            gap(),
            PillBtn('Save', kind: BtnKind.dark, expand: true, onTap: b > o ? null : () => Navigator.pop(ctx, true)),
          ]),
        );
      }),
    );
    if (save != true || !context.mounted) return;
    // Only these three fields are ever sent.
    await attempt(context, () => put('/api/partner/availability/${_key(day)}', {'day': _week[day.weekday - 1], 'allocated': o, 'blocked': b}),
        done: 'Saved');
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    return Loader<List<Map<String, dynamic>>>(
      title: 'Rooms',
      back: false,
      load: () => getList('/api/partner/availability'),
      builder: (context, rows, reload) {
        final byDate = {for (final r in rows) '${r['date']}'.split('T').first: r};
        final now = DateTime.now();
        return [
          note('“Offered” is how many rooms Checkdin can sell that day. “Blocked” are rooms you hold back.'),
          for (var i = 0; i < availabilityDays; i++) ...[
            if (i == 0 || DateTime(now.year, now.month, now.day + i).day == 1)
              SectionLabel('${monthsLong[DateTime(now.year, now.month, now.day + i).month - 1]} ${DateTime(now.year, now.month, now.day + i).year}'),
            Builder(builder: (context) {
              final day = DateTime(now.year, now.month, now.day + i);
              final r = byDate[_key(day)];
              final o = _int(r?['allocated']), bk = _int(r?['booked']), bl = _int(r?['blocked']);
              final free = o - bk - bl;
              return tile(Icons.bed_rounded, dateLabel(day),
                  sub: 'Offered $o · Booked $bk · Blocked $bl',
                  trailing: Tag('${free > 0 ? free : 0} free'),
                  onTap: api.can('availability') ? () => _edit(context, day, o, bl, reload) : null);
            }),
          ],
        ];
      },
    );
  }
}
