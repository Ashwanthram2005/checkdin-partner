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
              final at = DateTime.tryParse('${e['at'] ?? e['created_at']}')?.toLocal();
              return tile(Icons.history_rounded, '${e['action'] ?? ''}',
                  sub: '${e['actor'] ?? e['user'] ?? ''} · ${dayText(at)} ${at == null ? '' : timeText(at)}');
            }),
        ],
      );
}
