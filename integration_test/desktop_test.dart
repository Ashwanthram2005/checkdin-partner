// Opens the Windows app with sample data and saves screenshots of the desktop layout.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:partner/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  var n = 0;

  Future<void> wait(WidgetTester t, [int ms = 1500]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    n++;
    final view = t.binding.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    final size = view.size;
    final ratio = t.view.devicePixelRatio;
    final image = await t.runAsync(() => layer.toImage(Offset.zero & size, pixelRatio: ratio));
    final bytes = await t.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
    final f = File('screenshots/${n.toString().padLeft(2, '0')}_$name.png');
    f.createSync(recursive: true);
    f.writeAsBytesSync(bytes!.buffer.asUint8List());
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    if (f.evaluate().isEmpty) return;
    await t.tap(f.first, warnIfMissed: false);
    await wait(t);
  }

  testWidgets('desktop layout', (t) async {
    app.main();
    await wait(t, 5500);
    await shot(t, 'login');
    await tap(t, find.text('Try sample data'));
    await shot(t, 'home');
    await tap(t, find.text('Bookings'));
    await shot(t, 'bookings_split');
    await tap(t, find.text('Sample Guest B'));
    await shot(t, 'bookings_other_selected');
    await tap(t, find.text('Check in'));
    await shot(t, 'checkin_sheet');
    await t.timedDrag(find.byIcon(Icons.keyboard_double_arrow_right_rounded), const Offset(1900, 0), const Duration(milliseconds: 600));
    await wait(t);
    await shot(t, 'checkin_otp');
    await t.tapAt(const Offset(600, 40)); // outside the sheet closes it
    await wait(t);
    await tap(t, find.textContaining('Full day  '));
    await shot(t, 'bookings_full_day');
    await tap(t, find.text('Sample Guest F'));
    await shot(t, 'full_day_detail');
    await tap(t, find.textContaining('All  '));
    await tap(t, find.text('Rooms'));
    await shot(t, 'rooms');
    await tap(t, find.text('Earnings'));
    await shot(t, 'earnings');
    await tap(t, find.text('More'));
    await shot(t, 'more');
    await tap(t, find.text('Services'));
    await shot(t, 'services');
    await tap(t, find.text('More'));
    await tap(t, find.text('Guest chat'));
    await shot(t, 'chat_list_inside_menu');
    await tap(t, find.text('Sample Guest C'));
    await shot(t, 'chat');
    await tap(t, find.text('Home')); // the open chat closes with its tab
    await tap(t, find.text('More'));
    await t.scrollUntilVisible(find.text('Support & FAQs'), 250, scrollable: find.byType(Scrollable).last);
    await tap(t, find.text('Support & FAQs'));
    await shot(t, 'support');
    await tap(t, find.text('Payout Issue'));
    await shot(t, 'support_chat');
  });
}
