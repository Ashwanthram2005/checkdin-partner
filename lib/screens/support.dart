import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';
import '../widgets.dart';
import 'support_chat.dart';

const supportEmail = 'hello@checkdin.in';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});
  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final _loader = GlobalKey<LoaderState<List<SupportChat>>>();
  late final Poller _poller;

  @override
  void initState() {
    super.initState();
    _poller = Poller(const Duration(seconds: 15), () {
      // Not while a chat or the FAQs are open on top.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) _loader.currentState?.reload();
    });
  }

  @override
  void dispose() {
    _poller.dispose();
    super.dispose();
  }

  Future<void> _openChat(String id) async {
    await open(context, SupportChatScreen(id));
    await _loader.currentState?.reload(); // the replies are read now
  }

  @override
  Widget build(BuildContext context) => Loader<List<SupportChat>>(
        key: _loader,
        title: 'Support',
        load: getSupportChats,
        builder: (context, chats, _) => [
          PillBtn('New chat', kind: BtnKind.dark, expand: true, onTap: () async {
            await startSupportChat(context);
            await _loader.currentState?.reload();
          }),
          gap(),
          tile(Icons.help_outline_rounded, 'FAQs', sub: 'Answers to common questions', onTap: () => open(context, const FaqScreen())),
          tile(Icons.mail_outline_rounded, 'Email us',
              sub: supportEmail, onTap: () => launchUrl(Uri(scheme: 'mailto', path: supportEmail))),
          const SectionLabel('Your chats'),
          if (chats.isEmpty) empty('No chats yet', Icons.support_agent_rounded),
          for (final c in chats.where((c) => !c.resolved)) _chatTile(c),
          if (chats.any((c) => c.resolved)) const SectionLabel('Resolved'),
          for (final c in chats.where((c) => c.resolved)) _chatTile(c),
        ],
      );

  Widget _chatTile(SupportChat c) => tile(Icons.support_agent_rounded, c.category,
      sub: c.preview,
      subLines: 2,
      trailing: Padding(
        padding: const EdgeInsets.only(left: Sp.sm),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(c.lastLabel, style: TextStyle(fontSize: Fs.xs, color: C.muted)),
          const SizedBox(height: Sp.xs),
          Row(mainAxisSize: MainAxisSize.min, children: [
            ChatStatusTag(c.status),
            if (c.unread > 0) ...[const SizedBox(width: Sp.xs), CountBadge(c.unread)],
          ]),
        ]),
      ),
      onTap: () => _openChat(c.id));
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

const faqs = [
  ('How does a new hotel join Checkdin?', 'Apply at onboard.checkdin.in. After approval, the owner gets an email to set a password, then signs in here.'),
  ('How do guests check in?', 'Tap Check in on the booking and slide to send the OTP. Ask the guest for it, type it and slide to check in. Always check their photo ID.'),
  ('What if the guest cannot find the OTP?', 'After sending the OTP, tap "Guest can\'t find OTP?". Ask for the last 4 digits of the mobile number used for the booking, check the photo ID and slide to check in.'),
  ('What if a guest stays past check-out?', 'Their booking shows an "Overdue" tag in red. Check them out as soon as they leave so the room is free again.'),
  ('How do extension requests work?', 'A checked-in guest can ask to stay longer. Approve or decline it under Extension requests within 5 minutes. No answer counts as a no. After you approve, the guest pays and the check-out moves.'),
  ('How do I stop new bookings for a while?', 'On Home, switch yourself Offline. Existing bookings stay as they are. Switch back Online when ready.'),
  ('How do I block rooms on a date?', 'Open Rooms, tap the date, and set how many rooms are blocked.'),
  ('What does Checkdin charge my hotel?', 'A fixed fee per booking: ₹49 Hourly, ₹79 Day Use, ₹99 Full Day, plus GST. It starts only after we tell you at least 15 days before and the owner accepts it on the partner website. Earnings shows if it applies now.'),
  ('When do I get paid?', 'Every Wednesday, for stays that ended Monday to Sunday of the week before. On a bank holiday, the next working day. You do not need to ask for it. Earnings shows what is coming.'),
  ('How do I change my bank account?', 'The owner can change it on the Checkdin partner website. It is checked before payouts go to the new account.'),
  ('How do I add or remove staff?', 'The owner does this on the partner website, under Settings.'),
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
