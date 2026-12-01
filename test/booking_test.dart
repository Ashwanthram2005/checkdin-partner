import 'package:flutter_test/flutter_test.dart';
import 'package:partner/models.dart';

void main() {
  test('server statuses are grouped like the portal', () {
    expect(mapStatus('confirmed'), Status.upcoming);
    expect(mapStatus('checked_in'), Status.checkedIn);
    expect(mapStatus('checked_out'), Status.completed);
    expect(mapStatus('cancelled'), Status.cancelled);
    expect(mapStatus('no_show'), Status.noShow);
  });

  test('check-out is worked out from the duration', () {
    final b = Booking.fromJson({'id': 1, 'check_in': '2026-12-01T14:00:00', 'duration': '3', 'amount': '849'});
    expect(b.checkOut, DateTime(2026, 12, 1, 17));
    expect(b.stayLabel, '3 hrs');
    expect(b.amount, 849);
  });
}
