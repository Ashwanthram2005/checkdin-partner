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

  test('payouts are grouped by stage and summed', () {
    expect(stageOf('Paid'), PayoutStage.paid);
    expect(stageOf('On Process'), PayoutStage.processing);
    expect(stageOf('Pending'), PayoutStage.requested);
    final now = DateTime(2026, 12, 10);
    final list = [
      Payout.fromJson({'net': 1000, 'stage': 'Paid', 'paid_at': '2026-12-05T10:00:00'}),
      Payout.fromJson({'net': 500, 'stage': 'Pending'}),
    ];
    final s = Summary.from({}, {}, list, now);
    expect(s.paidThisMonth, 1000);
    expect(s.inTransit, 500);
    expect(Summary.from({'available_balance': 750, 'month_revenue': 9000}, {}, list, now).available, 750);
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
    expect(b.timeline.map((e) => e.$1), ['Booked', 'Checked in']);
    expect(roleName('prole4'), 'Housekeeping');
  });
}
