import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';
import 'account.dart';
import 'activity.dart';
import 'chat.dart';
import 'hotel.dart';
import 'photos.dart';
import 'pricing.dart';
import 'services_screen.dart';
import 'reports.dart';
import 'reviews.dart';
import 'support.dart';
import 'support_chat.dart';
import 'team.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget go(IconData icon, String title, Widget screen) => tile(icon, title, onTap: () => open(context, screen));
    return SafeArea(
      bottom: false,
      child: ListView(padding: const EdgeInsets.all(Sp.xl), children: [
        const Text('More', style: TextStyle(fontSize: Fs.h1, fontWeight: FontWeight.w800)),
        gap(Sp.lg),
        tile(Icons.person_outline_rounded, api.session.name.isEmpty ? 'Your profile' : api.session.name,
            sub: '${roleName(api.session.roleId)} · Hotel ID ${api.session.hotelId}', onTap: () => open(context, const ProfileScreen())),
        go(Icons.lock_outline_rounded, 'Change password', const ChangePasswordScreen()),
        go(Icons.swap_horiz_rounded, 'Switch property', const PropertiesScreen()),
        const SectionLabel('Property'),
        if (api.can('pricing')) go(Icons.tune_rounded, 'Services', const ServicesScreen()),
        if (api.can('pricing')) go(Icons.sell_rounded, 'Pricing', const PricingScreen()),
        go(Icons.apartment_rounded, 'Hotel details', const HotelScreen()),
        go(Icons.photo_library_rounded, 'Photos & amenities', const PhotosScreen()),
        const SectionLabel('Guests'),
        go(Icons.star_rounded, 'Reviews', const ReviewsScreen()),
        if (api.can('guests')) go(Icons.chat_rounded, 'Guest chat', const ConversationsScreen()),
        const SectionLabel('Business'),
        if (api.can('reports')) go(Icons.bar_chart_rounded, 'Reports', const ReportsScreen()),
        go(Icons.group_rounded, 'Team', const TeamScreen()),
        if (api.isOwner) go(Icons.history_rounded, 'Activity log', const ActivityScreen()),
        ValueListenableBuilder<int>(
          valueListenable: supportUnread,
          builder: (_, n, __) => tile(Icons.support_agent_rounded, 'Support & FAQs',
              sub: n == 0 ? null : 'New reply from Checkdin',
              trailing: n == 0 ? null : CountBadge(n),
              onTap: () => open(context, const SupportScreen())),
        ),
        gap(Sp.lg),
        PillBtn('Sign out', kind: BtnKind.outline, expand: true, onTap: () async {
          await httpApi.signOut();
          api = httpApi;
          if (context.mounted) Navigator.of(context, rootNavigator: true).pushNamedAndRemoveUntil('/login', (_) => false);
        }),
      ]),
    );
  }
}
