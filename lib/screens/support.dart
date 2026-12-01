import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

const supportPhone = '1800 313 2200';
const supportEmail = 'hello@checkdin.in';

class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context) => Loader<List<Map<String, dynamic>>>(
        title: 'Support',
        load: () => getList('/api/partner/support'),
        builder: (context, tickets, _) => [
          tile(Icons.call_rounded, 'Call partner support',
              sub: supportPhone, onTap: () => launchUrl(Uri(scheme: 'tel', path: supportPhone.replaceAll(' ', '')))),
          tile(Icons.mail_outline_rounded, 'Email us',
              sub: supportEmail, onTap: () => launchUrl(Uri(scheme: 'mailto', path: supportEmail))),
          const SectionLabel('Your tickets'),
          if (tickets.isEmpty) empty('No tickets', Icons.support_agent_rounded),
          for (final t in tickets)
            tile(Icons.confirmation_number_rounded, '${t['subject'] ?? 'Ticket'}',
                sub: '#${t['reference'] ?? t['id']} · ${t['category'] ?? ''}', trailing: Tag('${t['status'] ?? 'Open'}')),
        ],
      );
}
