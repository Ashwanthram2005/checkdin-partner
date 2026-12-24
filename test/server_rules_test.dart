import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/api.dart';
import 'package:partner/models.dart';
import 'package:partner/screens/booking_detail.dart';
import 'package:partner/screens/checkin_sheet.dart';
import 'package:partner/screens/support.dart';
import 'package:partner/services.dart';

/// Follows the rules of the Checkdin server (FlexiStay/backend), so a mismatch fails here and not at a hotel.
class _Server extends PartnerApi {
  final int bookings;
  final calls = <String>[];
  Map<dynamic, dynamic> lastBody = const {};
  bool codeSent = false;
  _Server({this.bookings = 0});

  @override
  Session get session => const Session(token: '', name: '', hotelId: 'H', roleId: 'prole1', userId: 'u');

  @override
  Future<dynamic> request(String path, {String method = 'GET', Object? body, bool auth = true}) async {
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
      if (!codeSent) throw const ApiError('No active check-in code for this booking. Request a new code.', 400);
      if (lastBody['otp'] != '4821') throw const ApiError('Invalid code. Please check the code and try again.', 400);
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

void main() {
  test('every booking loads, not only the first page', () async {
    final s = _use(_Server(bookings: 230));
    expect((await getBookings()).length, 230);
    expect(s.calls.length, 3);
  });

  test('new 4-digit and older 6-digit codes are accepted', () {
    expect([for (final c in ['4821', '482193', '482', '48219', '']) isCheckInCode(c)], [true, true, false, false, false]);
  });

  testWidgets('check-in asks the server to send the code first, then confirms it', (t) async {
    final s = _use(_Server());
    await _open(t, (c) => showCheckInSheet(c, _b({'duration': 3})));
    expect(s.codeSent, isTrue);
    await t.enterText(find.byType(TextField), '4821');
    await t.tap(find.text('Confirm check-in'));
    await t.pumpAndSettle();
    expect(s.lastBody['otp'], '4821');
    expect(find.text('Confirm check-in'), findsNothing); // the sheet closed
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
    expect(categoriesFor(Offered.fromPricing(const {'price_3h': 799, 'price_12h': 1899, 'price_fullday': 2499})), Category.values);
    expect(Offered.fromPricing(const {'price_12h': 1899}).hourly, isFalse);
  });
}
