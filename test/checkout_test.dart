import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/api.dart';
import 'package:partner/models.dart';
import 'package:partner/sample.dart';
import 'package:partner/screens/checkout_sheet.dart';

Booking _stay(String status) =>
    Booking.fromJson({'id': 'SAMPLE-103', 'guest_name': 'Guest C', 'status': status, 'check_in': '2026-12-01T10:00:00', 'duration': 3});

void main() {
  test('overdue is shown only for a checked-in guest past check-out', () {
    final now = DateTime(2026, 12, 1, 14, 25);
    expect(overdueText(_stay('checked_in'), now), 'Overdue by 1 h 25 min');
    expect(overdueText(_stay('checked_in'), DateTime(2026, 12, 1, 12)), isNull);
    expect(overdueText(_stay('checked_out'), now), isNull);
  });

  testWidgets('confirming checks the guest out', (tester) async {
    final previous = api;
    api = SampleApi();
    addTearDown(() => api = previous);
    bool? done;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => done = await showCheckOutSheet(context, _stay('checked_in')),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm check-out'));
    await tester.pumpAndSettle();
    expect(done, isTrue);
    final bookings = await getBookings();
    expect(bookings.firstWhere((b) => b.id == 'SAMPLE-103').status, Status.completed);
  });
}
