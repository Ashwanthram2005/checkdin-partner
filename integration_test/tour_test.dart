// Taps through every screen with sample data on an Android emulator and saves a screenshot of each.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:partner/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final report = <String>[];
  var n = 0;

  Future<void> wait(WidgetTester t, [int ms = 1500]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    n++;
    await binding.takeScreenshot('${n.toString().padLeft(2, '0')}_$name');
    await wait(t, 300);
  }

  final vertical = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);

  Future<bool> tap(WidgetTester t, Finder f, String what) async {
    try {
      if (f.evaluate().isEmpty && vertical.evaluate().isNotEmpty) {
        await t.drag(vertical.first, const Offset(0, 4000)); // start from the top, it may be above
        await wait(t, 900);
        if (f.evaluate().isEmpty) await t.scrollUntilVisible(f, 250, scrollable: vertical.first, maxScrolls: 20);
      }
      await t.ensureVisible(f.first);
      await wait(t, 300);
      await t.tap(f.first, warnIfMissed: false);
      await wait(t);
      report.add('OK    $what');
      return true;
    } catch (e) {
      report.add('FAIL  $what — ${'$e'.split('\n').first}');
      return false;
    }
  }

  Future<void> slide(WidgetTester t, String what) async {
    final knob = find.byIcon(Icons.keyboard_double_arrow_right_rounded);
    if (knob.evaluate().isEmpty) return report.add('FAIL  $what: no slider');
    await t.ensureVisible(knob);
    await wait(t, 300);
    await t.timedDrag(knob, const Offset(900, 0), const Duration(milliseconds: 600));
    await wait(t);
    report.add('OK    $what');
  }

  Future<void> back(WidgetTester t) async {
    await app.navigator.currentState?.maybePop();
    await wait(t, 900);
  }

  Future<void> scrollDown(WidgetTester t) async {
    if (vertical.evaluate().isEmpty) return;
    await t.drag(vertical.first, const Offset(0, -700));
    await wait(t, 800);
  }

  testWidgets('tap through the partner app', (t) async {
    app.main();
    await wait(t, 1600);
    await binding.convertFlutterSurfaceToImage();
    await wait(t, 200);
    await shot(t, 'splash');
    await wait(t, 3500);
    await shot(t, 'login');

    await tap(t, find.text('Try sample data'), 'Login > Try sample data');
    await shot(t, 'home');
    await scrollDown(t);
    await shot(t, 'home_bottom');
    if (await tap(t, find.text('Sample Guest A'), 'Home > arrival')) {
      await shot(t, 'home_arrival_detail');
      await back(t);
    }
    if (await tap(t, find.text('Extension requests'), 'Home > Extension requests')) {
      await shot(t, 'extensions');
      await back(t);
    }
    if (await tap(t, find.text('Notifications'), 'Home > Notifications')) {
      await shot(t, 'notifications');
      if (await tap(t, find.text('New booking'), 'Notifications > a booking')) {
        await shot(t, 'notification_opens_booking');
        await back(t);
      }
      await back(t);
    }

    // Bookings
    await tap(t, find.byIcon(Icons.calendar_month_rounded), 'Tab > Bookings');
    await shot(t, 'bookings');
    if (await tap(t, find.text('Sample Guest A'), 'Bookings > open booking')) {
      await shot(t, 'booking_detail');
      await scrollDown(t);
      await shot(t, 'booking_detail_bottom');
      if (await tap(t, find.text('Get help with this booking'), 'Booking > Get help')) {
        await shot(t, 'booking_help');
        await back(t);
      }
      if (await tap(t, find.text('Cancel this booking'), 'Booking > Cancel this booking')) {
        await shot(t, 'cancel_reasons');
        await tap(t, find.text('Other'), 'Cancel > pick reason');
        await shot(t, 'cancel_confirm');
        await tap(t, find.text('Keep booking'), 'Cancel > Keep booking');
      }
      if (await tap(t, find.textContaining('Message'), 'Booking > Message guest')) {
        await shot(t, 'chat_from_booking');
        await back(t);
      }
      await back(t);
    }
    if (await tap(t, find.text('Check in'), 'Bookings > Check in')) {
      await shot(t, 'checkin_start');
      await slide(t, 'Check-in > Slide to send OTP');
      await shot(t, 'checkin_otp');
      await tap(t, find.text("Guest can't find OTP?"), "Check-in > Guest can't find OTP?");
      await shot(t, 'checkin_mobile_number');
      await t.enterText(find.byType(TextField).last, '9999');
      await tap(t, find.byType(Checkbox), 'Check-in > ID tick');
      await slide(t, 'Check-in > Slide with wrong digits');
      await shot(t, 'checkin_wrong_digits');
      await t.enterText(find.byType(TextField).last, '1234');
      await wait(t, 500);
      await shot(t, 'checkin_ready_to_slide');
      await slide(t, 'Check-in > Slide to check in');
      await shot(t, 'checkin_done');
      await tap(t, find.text('Done'), 'Check-in > Done');
      await shot(t, 'after_checkin');
    }
    if (await tap(t, find.textContaining('Full day  '), 'Bookings > Full day filter')) {
      await shot(t, 'bookings_full_day_filter');
      await tap(t, find.text('Sample Guest F'), 'Open full-day booking');
      await shot(t, 'full_day_detail');
      await back(t);
      await tap(t, find.textContaining('All  '), 'Bookings > All filter');
    }
    await tap(t, find.textContaining('Checked In  '), 'Bookings > Checked In tab');
    await shot(t, 'bookings_checked_in');
    if (await tap(t, find.text('Check out'), 'Bookings > Check out')) {
      await shot(t, 'checkout_sheet');
      await tap(t, find.text('Confirm check-out'), 'Check-out > Confirm');
      await shot(t, 'after_checkout');
    }

    // Rooms
    await tap(t, find.byIcon(Icons.bed_rounded), 'Tab > Rooms');
    await shot(t, 'rooms');
    if (await tap(t, find.textContaining(' free'), 'Rooms > edit a day')) {
      await shot(t, 'rooms_edit');
      await back(t);
    }

    // Earnings
    await tap(t, find.byIcon(Icons.account_balance_wallet_rounded), 'Tab > Earnings');
    await shot(t, 'earnings');
    await scrollDown(t);
    await shot(t, 'earnings_bottom');

    // More, and every item in it
    await tap(t, find.byIcon(Icons.menu_rounded), 'Tab > More');
    await shot(t, 'more');
    for (final item in [
      'Hotel ID',
      'Change password',
      'Switch property',
      'Services',
      'Pricing',
      'Hotel details',
      'Photos & amenities',
      'Reviews',
      'Guest chat',
      'Reports',
      'Team',
      'Activity log',
      'Support & FAQs',
    ]) {
      final name = item.toLowerCase().replaceAll(RegExp('[^a-z]+'), '_');
      if (!await tap(t, find.textContaining(item), 'More > $item')) continue;
      await shot(t, name);
      if (item == 'Change password') {
        await tap(t, find.text('Change password').last, 'Change password > submit empty');
        await shot(t, 'change_password_error');
      }
      if (item == 'Services') {
        if (await tap(t, find.text('Turn off').last, 'Services > Turn off Full Day')) {
          await shot(t, 'services_turn_off_warning');
          await tap(t, find.text('Cancel'), 'Services > Cancel');
        }
      }
      if (item == 'Guest chat') {
        if (await tap(t, find.text('Sample Guest C'), 'Guest chat > open chat')) {
          await shot(t, 'chat');
          await tap(t, find.text('Room ready'), 'Chat > quick reply');
          await tap(t, find.byIcon(Icons.send_rounded), 'Chat > send');
          await shot(t, 'chat_sent');
          await back(t);
        }
      }
      if (item == 'Support & FAQs') {
        if (await tap(t, find.text('Payout Issue'), 'Support > open a chat')) {
          await shot(t, 'support_chat');
          await t.enterText(find.byType(TextField).last, 'Thank you, that worked.');
          await tap(t, find.byIcon(Icons.send_rounded), 'Support chat > Send');
          await shot(t, 'support_chat_sent');
          await wait(t, 8500);
          await shot(t, 'support_chat_read');
          await back(t);
        }
        if (await tap(t, find.text('Technical Issue'), 'Support > open a resolved chat')) {
          await shot(t, 'support_chat_resolved');
          await back(t);
        }
        if (await tap(t, find.text('New chat'), 'Support > New chat')) {
          await shot(t, 'support_new_chat');
          await back(t);
        }
        if (await tap(t, find.text('FAQs'), 'Support > FAQs')) {
          await tap(t, find.text('How do guests check in?'), 'FAQs > open a question');
          await shot(t, 'faqs');
          await back(t);
        }
      }
      await back(t);
    }

    // ignore: avoid_print
    print('TOUR REPORT\n${report.join('\n')}\nEND REPORT');
  });
}
