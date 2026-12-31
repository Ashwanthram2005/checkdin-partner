import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/api.dart';
import 'package:partner/models.dart';
import 'package:partner/sample.dart';
import 'package:partner/screens/chat.dart';

class _As extends PartnerApi {
  final String role;
  _As(this.role);
  @override
  Session get session => Session(token: '', name: '', hotelId: 'H', roleId: role, userId: 'u');
  @override
  Future<dynamic> request(String path, {String method = 'GET', Object? body, bool auth = true, String? idempotencyKey}) async => null;
}

void main() {
  test('roles follow the portal table', () {
    final reception = _As('prole3'), housekeeping = _As('prole4'), night = _As('prole5'), unknown = _As('x');
    expect(reception.can('checkin') && reception.can('checkout') && reception.can('reject'), isTrue);
    expect(reception.can('pricing') || reception.can('finance'), isFalse);
    expect(housekeeping.can('availability'), isTrue);
    expect(housekeeping.can('checkin') || housekeeping.can('guests'), isFalse);
    expect(night.can('guests') && night.can('finance') && night.can('reports'), isTrue);
    expect(night.can('accept') || night.can('checkin'), isFalse);
    expect(unknown.can('bookings') || unknown.isOwner, isFalse); // like the server: an unknown role may do nothing
    expect(_As('prole1').can('anything'), isTrue);
  });

  test('cancel by property cancels the booking', () async {
    final previous = api;
    api = SampleApi();
    addTearDown(() => api = previous);
    await cancelBooking('SAMPLE-101', 'maintenance');
    expect((await getBookings()).firstWhere((b) => b.id == 'SAMPLE-101').status, Status.cancelled);
  });

  testWidgets('hotel can send a chat message', (tester) async {
    final previous = api;
    api = SampleApi();
    addTearDown(() => api = previous);
    await tester.pumpWidget(const MaterialApp(home: ChatScreen(bookingId: 'SAMPLE-103', guest: 'Sample Guest C')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Hi, can I get an extra towel please?'), findsOneWidget);
    await tester.tap(find.text('Room ready'));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.pump();
    expect(find.text('Hi Sample, your room is ready. See you soon!'), findsOneWidget);
    await tester.pumpWidget(const SizedBox()); // stop the refresh timer
  });
}
