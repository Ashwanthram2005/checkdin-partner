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
        builder: (context, tickets, reload) => [
          PillBtn('Raise a support request', kind: BtnKind.dark, expand: true, onTap: () async {
            final sent = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const NewTicketScreen()));
            if (sent == true) reload();
          }),
          gap(),
          tile(Icons.help_outline_rounded, 'FAQs', sub: 'Answers to common questions', onTap: () => open(context, const FaqScreen())),
          tile(Icons.call_rounded, 'Call partner support',
              sub: supportPhone, onTap: () => launchUrl(Uri(scheme: 'tel', path: supportPhone.replaceAll(' ', '')))),
          tile(Icons.mail_outline_rounded, 'Email us',
              sub: supportEmail, onTap: () => launchUrl(Uri(scheme: 'mailto', path: supportEmail))),
          const SectionLabel('Your requests'),
          if (tickets.isEmpty) empty('No requests yet', Icons.support_agent_rounded),
          for (final t in tickets)
            tile(Icons.confirmation_number_rounded, '${t['subject'] ?? 'Request'}',
                sub: '#${t['reference'] ?? t['id']} · ${t['category'] ?? ''}',
                trailing: Tag('${t['status'] ?? 'Open'}'),
                onTap: () => _showTicket(context, t)),
        ],
      );
}

/// Must match the server's list word for word, or the request is refused.
const ticketCategories = [
  'Booking Issue',
  'Guest at the front desk',
  'Payment Issue',
  'Payout Issue',
  'Pricing Issue',
  'Property Verification',
  'Account Access',
  'Technical Issue',
  'Other',
];

class NewTicketScreen extends StatefulWidget {
  const NewTicketScreen({super.key});
  @override
  State<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends State<NewTicketScreen> {
  final _subject = TextEditingController(), _details = TextEditingController();
  String _category = ticketCategories.first;
  bool _callback = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    _subject.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final subject = _subject.text.trim(), details = _details.text.trim();
    setState(() => _error = subject.length < 4
        ? 'Add a short subject.'
        : details.length < 10
            ? 'Tell us a little more about the problem.'
            : null);
    if (_error != null || _busy) return;
    setState(() => _busy = true);
    final ok = await attempt(
        context,
        () => post('/api/partner/support',
            {'category': _category, 'subject': subject, 'description': _callback ? '$details\n\nPlease call me back.' : details}),
        done: 'Request sent. We will get back to you soon.');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(Sp.xl), children: [
            const TitleBar(title: 'New request'),
            gap(Sp.lg),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: boxed('Category'),
              items: [for (final c in ticketCategories) DropdownMenuItem(value: c, child: Text(c))],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            gap(),
            TextField(controller: _subject, maxLength: 100, decoration: boxed('Subject')),
            gap(Sp.sm),
            TextField(controller: _details, minLines: 4, maxLines: 8, maxLength: 2000, decoration: boxed('What happened?')),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _callback,
              onChanged: (v) => setState(() => _callback = v ?? false),
              title: const Text('Call me back'),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: Sp.md), child: Text(_error!, style: TextStyle(color: C.red))),
            PillBtn('Send request', kind: BtnKind.dark, expand: true, loading: _busy, onTap: _send),
          ]),
        ),
      );
}

const faqs = [
  ('How does a new hotel join Checkdin?', 'Apply at onboard.checkdin.in. After approval, the owner gets an email to set a password, then signs in here.'),
  ('How do guests check in?', 'Tap Check in on the booking and slide to send the OTP. Ask the guest for it, type it and slide to check in. Always check their photo ID.'),
  ('What if the guest cannot find the OTP?', 'After sending the OTP, tap "Guest can\'t find OTP?". Ask for the last 4 digits of the mobile number used for the booking, check the photo ID and slide to check in.'),
  ('What if a guest stays past check-out?', 'Their booking shows an "Overdue" tag in red. Check them out as soon as they leave so the room is free again.'),
  ('How do extension requests work?', 'A checked-in guest can ask to stay longer. Approve or decline it under Extension requests within 5 minutes. No answer counts as a no. After you approve, the guest pays and the check-out moves.'),
  ('How do I stop new bookings for a while?', 'On Home, switch yourself Offline. Existing bookings stay as they are. Switch back Online when ready.'),
  ('How do I block rooms on a date?', 'Open Rooms, tap the date, and set how many rooms are blocked.'),
  ('What does Checkdin charge my hotel?', '₹0 in the launch offer. When the offer ends, a fixed fee per booking applies: ₹49 Hourly, ₹79 Day Use, ₹99 Full Day, plus GST. We tell you at least 15 days before.'),
  ('When do I get paid?', 'Every Wednesday, for stays that ended Monday to Sunday of the week before. On a bank holiday, the next working day. You do not need to ask for it. Earnings shows what is coming.'),
  ('How do I change my bank account?', 'The owner can change it on the Checkdin partner website. It is checked before payouts go to the new account.'),
  ('How do I add or remove staff?', 'Only the owner can do this. Contact Checkdin support with the person\'s name, phone and role.'),
  ('Can I cancel a booking?', 'Yes, open a confirmed booking and tap "Cancel this booking". The guest gets a full refund. Please do this only when the room really cannot be given.'),
];

class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: ListView(padding: const EdgeInsets.all(Sp.xl), children: [
            const TitleBar(title: 'FAQs'),
            gap(Sp.lg),
            for (final (q, a) in faqs)
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.sm),
                child: WhiteCard(
                  padding: EdgeInsets.zero,
                  child: Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      title: Text(q, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700)),
                      childrenPadding: const EdgeInsets.fromLTRB(Sp.lg, 0, Sp.lg, Sp.lg),
                      expandedAlignment: Alignment.centerLeft,
                      children: [Text(a, style: TextStyle(color: C.muted, height: 1.45))],
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );
}


void _showTicket(BuildContext context, Map<String, dynamic> t) {
  String v(List<String> keys) {
    for (final k in keys) {
      if (t[k] != null && '${t[k]}'.isNotEmpty) return '${t[k]}';
    }
    return '';
  }

  final updated = DateTime.tryParse(v(['updated_at', 'updatedAt', 'created_at', 'createdAt']))?.toLocal();
  final messages = t['messages'] is List ? asList(t['messages']) : const <Map<String, dynamic>>[];
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => BottomBar(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(v(['subject']).isEmpty ? 'Support request' : v(['subject']), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w800)),
        gap(Sp.sm),
        infoRow('Reference', '#${v(['reference', 'id'])}'),
        infoRow('Category', v(['category']).isEmpty ? '—' : v(['category'])),
        infoRow('Status', v(['status']).isEmpty ? 'Open' : v(['status'])),
        if (updated != null) infoRow('Last update', dateLabel(updated)),
        for (final m in messages) ...[
          gap(),
          WhiteCard(
            color: m['role'] == 'Agent' ? C.limeSoft : C.bg,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${m['role'] == 'Agent' ? 'Checkdin' : 'You'} · ${m['at'] ?? ''}', style: TextStyle(fontSize: Fs.sm, color: C.muted)),
              const SizedBox(height: Sp.xs),
              Text('${m['body'] ?? ''}', style: const TextStyle(fontSize: Fs.md, height: 1.4)),
            ]),
          ),
        ],
        gap(),
        note('Need it faster? Call $supportPhone.'),
        ]),
      ),
    ),
  );
}
