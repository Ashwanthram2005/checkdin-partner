import 'package:flutter_test/flutter_test.dart';
import 'package:partner/models.dart';
import 'package:partner/screens/account.dart';
import 'package:partner/screens/earnings.dart';

void main() {
  test('new password rules', () {
    expect(passwordProblem('', 'abc12345', 'abc12345'), isNotNull);
    expect(passwordProblem('old1pass', 'short1', 'short1'), contains('8'));
    expect(passwordProblem('old1pass', 'abcdefgh', 'abcdefgh'), contains('number'));
    expect(passwordProblem('old1pass', 'newpass12', 'newpass13'), contains('match'));
    expect(passwordProblem('old1pass', 'newpass12', 'newpass12'), isNull);
  });

  test('a payout row says when the money is sent', () {
    const days = {'A': '2026-12-30'};
    expect(payoutNote({'reference': 'A', 'transferStatus': 'HELD'}, days), 'To be sent on Wed, 30 Dec');
    expect(payoutNote({'reference': 'B', 'transferStatus': 'HELD'}, days), 'Held until the stay ends');
    expect(payoutNote({'reference': 'A', 'transferStatus': 'RELEASED'}, days), 'Sent to your bank');
  });

  test('booking timeline and details are read from the server', () {
    final b = Booking.fromJson({
      'id': 'B1',
      'status': 'checked_in',
      'check_in': '2026-12-01T10:00:00',
      'duration': 3,
      'id_proof': 'Aadhaar',
      'special_requests': 'Early check-in',
      'payment_method': 'UPI',
      'timeline': '[{"action":"created","at":"2026-12-01T08:00:00"},{"action":"checkin","at":"2026-12-01T10:05:00"}]',
    });
    expect(b.idProof, 'Aadhaar');
    expect(b.specialRequests, 'Early check-in');
    expect(b.paymentMethod, 'UPI');
    expect(b.timeline.map((e) => e.$1), ['Booked', 'Checked In']);
    expect(roleName('prole4'), 'Housekeeping');
  });
}
