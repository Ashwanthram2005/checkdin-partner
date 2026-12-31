import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/api.dart';
import 'package:partner/models.dart';
import 'package:partner/screens/booking_detail.dart';
import 'package:partner/screens/checkin_sheet.dart';
import 'package:partner/screens/extensions.dart';
import 'package:partner/screens/hotel.dart';
import 'package:partner/screens/support.dart';
import 'package:partner/services.dart';

/// Follows the rules of the Checkdin server (FlexiStay/backend), so a mismatch fails here and not at a hotel.
class _Server extends PartnerApi {
  final int bookings;
  final calls = <String>[];
  Map<dynamic, dynamic> lastBody = const {};
  bool codeSent = false, locked = false, knowsPhone = true;
  _Server({this.bookings = 0});

  @override
  Session get session => const Session(token: '', name: '', hotelId: 'H', roleId: 'prole1', userId: 'u');

  @override
  Future<dynamic> request(String path, {String method = 'GET', Object? body, bool auth = true, String? idempotencyKey}) async {
    calls.add('$method $path');
    lastBody = body is Map ? body : const {};
    final uri = Uri.parse(path);
    if (uri.path == '/api/partner/bookings') {
      final page = int.parse(uri.queryParameters['page'] ?? '1');
      final limit = int.parse(uri.queryParameters['limit'] ?? '20').clamp(1, 100);
      final from = (page - 1) * limit;
      return {
        'data': [
          for (var i = from; i < bookings && i < from + limit; i++) {'id': 'B$i', 'status': 'confirmed', 'duration': 3}
        ],
        'pages': (bookings / limit).ceil().clamp(1, 1000),
      };
    }
    if (path.endsWith('/checkin/send-otp')) {
      codeSent = true;
      return {'ok': true, 'otpSent': true};
    }
    if (path.endsWith('/checkin')) {
      if (locked) throw const ApiError('Too many wrong tries. Wait 30 minutes and try again.', 429, 'TOO_MANY_ATTEMPTS');
      if (!codeSent) throw const ApiError('Please start again.', 400, 'NO_CHALLENGE');
      if (lastBody['method'] == 'phone_last4') {
        if (!knowsPhone) throw const ApiError('Invalid code.', 400, 'OTP_INVALID');
        if (lastBody['phoneLast4'] != '2345') throw const ApiError("These digits don't match the booking.", 400, 'PHONE_DIGITS_MISMATCH');
      } else if (lastBody['otp'] != '4821') {
        throw const ApiError('Invalid code. Please check the code and try again.', 400, 'OTP_INVALID');
      }
    }
    return <String, Object>{};
  }
}

_Server _use(_Server s) {
  final previous = api;
  api = s;
  addTearDown(() => api = previous);
  return s;
}

Booking _b(Map<String, Object?> extra) =>
    Booking.fromJson({'id': 'B1', 'guest_name': 'Asha', 'status': 'confirmed', 'check_in': '2026-12-26T09:00:00', ...extra});

Future<void> _open(WidgetTester t, Future<Object?> Function(BuildContext) job) async {
  await t.pumpWidget(MaterialApp(
    home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => job(c), child: const Text('open')))),
  ));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

final _knob = find.byIcon(Icons.keyboard_double_arrow_right_rounded);

Future<void> _slide(WidgetTester t) async {
  await t.ensureVisible(_knob);
  await t.drag(_knob, const Offset(900, 0), warnIfMissed: false);
  await t.pumpAndSettle();
}

Future<void> _toPhone(WidgetTester t) async {
  await _open(t, (c) => showCheckInSheet(c, _b({'duration': 3})));
  await _slide(t);
  await t.tap(find.text("Guest can't find OTP?"));
  await t.pumpAndSettle();
}

void main() {
  test('every booking loads, not only the first page', () async {
    final s = _use(_Server(bookings: 230));
    expect((await getBookings()).length, 230);
    expect(s.calls.length, 3);
  });

  test('new 4-digit and older 6-digit codes are accepted', () {
    expect([for (final c in ['4821', '482193', '482', '48219', '']) isCheckInCode(c)], [true, true, false, false, false]);
  });

  testWidgets('a tap never sends the OTP or checks in, a full slide does', (t) async {
    final s = _use(_Server());
    var checkedIn = false;
    await _open(t, (c) async => checkedIn = await showCheckInSheet(c, _b({'duration': 3})));
    await t.tap(_knob, warnIfMissed: false);
    await t.pumpAndSettle();
    await t.drag(_knob, const Offset(120, 0)); // let go halfway
    await t.pumpAndSettle();
    expect(s.calls, isEmpty);
    await _slide(t);
    expect(s.codeSent, isTrue);

    await _slide(t); // no OTP typed yet: the slider is off
    expect(s.calls.length, 1);
    await t.enterText(find.byType(TextField), '4821');
    await t.pump();
    await t.tap(_knob, warnIfMissed: false);
    await t.pumpAndSettle();
    expect(s.calls.length, 1);
    await _slide(t);
    expect(s.lastBody, {'purpose': 'checkin', 'otp': '4821'});
    expect(find.textContaining('Verified with OTP'), findsOneWidget);
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    expect(checkedIn, isTrue);
  });

  testWidgets('mobile number check-in needs 4 digits and the photo ID tick', (t) async {
    final s = _use(_Server());
    await _toPhone(t);
    await t.enterText(find.byType(TextField), '1111');
    await t.pump();
    await _slide(t);
    expect(s.calls.length, 1); // no tick, nothing sent
    await t.tap(find.byType(Checkbox));
    await t.pump();
    await _slide(t);
    expect(find.text("These digits don't match the booking."), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(t.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    await t.enterText(find.byType(TextField), '2345');
    await t.pump();
    await _slide(t);
    expect(s.lastBody, {'purpose': 'checkin', 'method': 'phone_last4', 'phoneLast4': '2345', 'idChecked': true});
    expect(find.textContaining('Verified with mobile number'), findsOneWidget);
    expect(s.calls.where((c) => c.endsWith('send-otp')).length, 1); // changing screens sent no new OTP
  });

  testWidgets('too many wrong tries locks with the time the server gives', (t) async {
    _use(_Server()..locked = true);
    await _toPhone(t);
    await t.enterText(find.byType(TextField), '1111');
    await t.tap(find.byType(Checkbox));
    await t.pump();
    await _slide(t);
    expect(find.text('Too many wrong tries'), findsOneWidget);
    expect(find.textContaining('Wait 30 minutes'), findsOneWidget);
  });

  testWidgets('a server without mobile number check-in is explained', (t) async {
    _use(_Server()..knowsPhone = false);
    await _toPhone(t);
    await t.enterText(find.byType(TextField), '2345');
    await t.tap(find.byType(Checkbox));
    await t.pump();
    await _slide(t);
    expect(find.text('Mobile number check-in is not available yet. Go back and use the OTP.'), findsOneWidget);
  });

  test('the full mobile number is kept only while the guest is checked in', () {
    final before = _b({'guest_phone': '+919840012345'}), masked = _b({'guest_phone_masked': '+91 98400 1••••'});
    expect([before.phone, before.phoneMasked, masked.phoneMasked], ['', '+91 98400 1••••', '+91 98400 1••••']);
    expect(_b({'guest_phone': '9840012345', 'status': 'checked_in'}).phone, '9840012345');
    expect(_b({'guest_phone': '9840012345', 'status': 'checked_out'}).phone, '');
  });

  test('check-in opens when the server says, else on the arrival day', () {
    final day = _b({}), timed = _b({'check_in_opens_at': '2026-12-26T08:00:00'});
    expect([day.checkInOpen(DateTime(2026, 12, 25, 23)), day.checkInOpen(DateTime(2026, 12, 26))], [false, true]);
    expect([timed.checkInOpen(DateTime(2026, 12, 26, 7)), timed.checkInOpen(DateTime(2026, 12, 26, 8))], [false, true]);
  });

  test('unpaid, walk-in and extended bookings are read right', () {
    expect(_b({'status': 'awaiting_payment'}).status, Status.awaitingPayment);
    expect([_b({'source': 'walk_in'}).external, _b({'source': 'checkdin'}).external, _b({}).external], [true, false, false]);
    expect(_b({'duration': 3, 'extended_until': '2026-12-26T14:00:00'}).checkOut, DateTime(2026, 12, 26, 14));
    final paying = _b({'extension_status': 'Approved', 'extension_payment_status': 'pending', 'extension_extra_hours': 1});
    expect(paying.extension!.label, 'Approved, guest is paying');
  });

  test('reasons for declining an extension are the website ones', () {
    expect(extensionReasons, ['Capacity Unavailable', 'Housekeeping Requirement', 'Operational Constraints', 'Hotel Policy', 'Other']);
    expect(indianStates.length, 36);
  });

  test('cancel reasons and support categories are the ones the server knows', () {
    expect(cancelReasons.keys, ['room_unavailable', 'maintenance', 'guest_request', 'guest_unreachable', 'other']);
    const server = [
      'Booking Issue', 'Payment Issue', 'Payout Issue', 'Property Verification', //
      'Technical Issue', 'Account Access', 'Pricing Issue', 'Other', 'Guest at the front desk',
    ];
    expect(ticketCategories.toSet(), server.toSet());
  });

  testWidgets('cancelling for another reason needs the reason written down', (t) async {
    final s = _use(_Server());
    await _open(t, (c) => confirmCancel(c, _b({'duration': 3})));
    await t.tap(find.text('Other'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cancel booking'));
    await t.pumpAndSettle();
    expect(s.calls, isEmpty); // nothing sent without a reason
    await t.enterText(find.byType(TextField), 'Guest had no photo ID');
    await t.pump();
    await t.tap(find.text('Cancel booking'));
    await t.pumpAndSettle();
    expect(s.lastBody, {'reason': 'other', 'comment': 'Guest had no photo ID'});
  });

  test('Day Use is its own stay type, including older 12-hour bookings', () {
    final day = _b({'stay_type': 'dayuse', 'duration': 12}), old = _b({'stay_type': 'hourly', 'duration': 12});
    final hourly = _b({'stay_type': 'hourly', 'duration': 9});
    expect(day.dayUse && old.dayUse && !hourly.dayUse, isTrue);
    expect(day.stayLabel, 'Day Use');
    expect([day, old, hourly].where(Category.hourly.matches), [hourly]);
  });
}
