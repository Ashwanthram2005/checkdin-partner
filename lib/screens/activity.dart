import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import '../widgets.dart';

class ActivityScreen extends StatelessWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context) => Loader<List<Map<String, dynamic>>>(
        title: 'Activity log',
        load: () => getList('/api/partner/audit-log'),
        builder: (context, entries, _) => [
          if (entries.isEmpty) empty('Nothing logged yet', Icons.history_rounded),
          for (final e in entries)
            Builder(builder: (context) {
              final at = DateTime.tryParse('${e['time']}')?.toLocal();
              return tile(Icons.history_rounded, '${e['detail'] ?? e['action'] ?? ''}',
                  sub: '${e['actor'] ?? ''} · ${dayText(at)} ${at == null ? '' : timeText(at)}');
            }),
        ],
      );
}
