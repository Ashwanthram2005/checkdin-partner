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

  /// [allocated] is what was saved for that day; 0 means the hotel's own room count ([rooms]) is used.
  Future<void> _edit(BuildContext context, DateTime day, int allocated, int rooms, int blocked, Future<void> Function() reload) async {
    final offered = allocated > 0 ? allocated : rooms;
    var o = offered, b = blocked;
    final save = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        Widget stepper(String label, int v, void Function(int) change, {int min = 0}) => Padding(
              padding: const EdgeInsets.symmetric(vertical: Sp.sm),
              child: Row(children: [
                Expanded(child: Text(label, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700))),
                CircleBtn(icon: Icons.remove_rounded, bg: C.bg, shadow: false, onTap: () => set(() => change(v > min ? v - 1 : min))),
                SizedBox(width: 56, child: Text('$v', textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.h2, fontWeight: FontWeight.w800))),
                CircleBtn(icon: Icons.add_rounded, bg: C.bg, shadow: false, onTap: () => set(() => change(v < 999 ? v + 1 : v))),
              ]),
            );
        return BottomBar(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(dateLabel(day), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800)),
            gap(),
            stepper('Rooms offered', o, (v) => o = v, min: 1),
            stepper('Rooms blocked', b, (v) => b = v),
            note('To stop sales for a day, block all its rooms.'),
            if (b > o) Text('Blocked cannot be more than offered.', style: TextStyle(color: C.red)),
            gap(),
            PillBtn('Save', kind: BtnKind.dark, expand: true, onTap: b > o ? null : () => Navigator.pop(ctx, true)),
          ]),
        );
      }),
    );
    if (save != true || !context.mounted) return;
    // Only these three fields are ever sent.
    await attempt(context, () => put('/api/partner/availability/${_key(day)}', {'day': _week[day.weekday - 1], 'allocated': o == offered ? allocated : o, 'blocked': b}),
        done: 'Saved');
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    return Loader<(List<Map<String, dynamic>>, int)>(
      title: 'Rooms',
      back: false,
      load: () async => (await getList('/api/partner/availability'), _int((await getSettings())['rooms'])),
      builder: (context, d, reload) {
        final rooms = d.$2;
        final byDate = {for (final r in d.$1) '${r['date']}'.split('T').first: r};
        final now = DateTime.now();
        return [
          note('“Free” is how many rooms Checkdin can still sell that day. “Blocked” are rooms you hold back.'),
          for (var i = 0; i < availabilityDays; i++) ...[
            if (i == 0 || DateTime(now.year, now.month, now.day + i).day == 1)
              SectionLabel('${monthsLong[DateTime(now.year, now.month, now.day + i).month - 1]} ${DateTime(now.year, now.month, now.day + i).year}'),
            Builder(builder: (context) {
              final day = DateTime(now.year, now.month, now.day + i);
              final r = byDate[_key(day)];
              final saved = _int(r?['allocated']), bk = _int(r?['occupied']), own = _int(r?['external']), bl = _int(r?['blocked']);
              final offered = saved > 0 ? saved : rooms;
              // A day the server has no row for has nothing booked or blocked yet.
              final free = r == null ? rooms : _int(r['sellable']);
              final unknown = offered == 0; // the hotel's room count is not set
              return tile(Icons.bed_rounded, dateLabel(day),
                  sub: [
                    if (!unknown) 'Rooms $offered',
                    'Booked $bk${own > 0 ? ' ($own added by you)' : ''}',
                    'Blocked $bl',
                  ].join(' · '),
                  trailing: r?['stop_sell'] == true
                      ? Tag('Closed', bg: C.redSoft, fg: C.red)
                      : Tag(unknown ? 'Open' : '$free free', bg: !unknown && free == 0 ? C.bg : null, fg: !unknown && free == 0 ? C.muted : null),
                  onTap: api.can('availability') ? () => _edit(context, day, saved, rooms, bl, reload) : null);
            }),
          ],
        ];
      },
    );
  }
}
