import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

class TeamScreen extends StatelessWidget {
  const TeamScreen({super.key});

  @override
  Widget build(BuildContext context) => Loader<List<Map<String, dynamic>>>(
        title: 'Team',
        load: () => getList('$propertyPath/staff'),
        builder: (context, staff, _) => [
          if (staff.isEmpty) empty('No team members', Icons.group_rounded),
          for (final m in staff)
            tile(Icons.person_outline_rounded, '${m['name'] ?? ''}',
                sub: '${m['roleName'] ?? m['role_name'] ?? m['roleId'] ?? ''}',
                trailing: switch (m['status']) {
                  'invited' => const Tag('Invited'),
                  'expired' => const Tag('Invite expired'),
                  _ => m['active'] == false ? const Tag('Inactive') : null,
                }),
          gap(),
          note('Only the owner can add or remove staff, on the partner website under Settings.'),
        ],
      );
}
