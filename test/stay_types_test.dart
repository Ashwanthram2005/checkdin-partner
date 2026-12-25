import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/api.dart';
import 'package:partner/models.dart';
import 'package:partner/sample.dart';
import 'package:partner/screens/services_screen.dart';
import 'package:partner/services.dart';

Booking _b(String id, {bool fullDay = false, String status = 'confirmed', String pay = 'Paid', String day = '2026-12-05'}) =>
    Booking.fromJson({
      'id': id,
      'guest_name': 'Guest $id',
      'status': status,
      'check_in': '${day}T14:00:00',
      'duration': fullDay ? 23 : 3,
      'payment_status': pay,
      if (fullDay) 'stay_type': 'FULL_DAY',
      if (fullDay) 'price_breakdown': {'lateHours': 2, 'lateTime': '13:00'},
    });

Offered _offers(Set<String> on) => Offered.fromServices({
      'services': [
        for (final k in ['hourly', 'fullday']) {'service': k, 'enabled': on.contains(k)}
      ],
      'dayUse': {'service': 'dayuse', 'enabled': on.contains('dayuse')},
    });

void main() {
  test('Scenario A: hourly-only hotel shows All and Hourly only', () {
    expect(categoriesFor(_offers({'hourly'})), [Category.all, Category.hourly]);
  });

  test('Scenario B: full-day-only hotel shows All and Full Day only', () {
    expect(categoriesFor(_offers({'fullday'})), [Category.all, Category.fullDay]);
  });

  test('Scenario C: both, and each filter shows the right bookings', () {
    expect(categoriesFor(_offers({'hourly', 'fullday'})), [Category.all, Category.hourly, Category.fullDay]);
    final all = [_b('H1'), _b('H2', pay: 'Pending'), _b('F1', fullDay: true)];
    List<String> ids(Category c) => applyFilters(all, statuses: {Status.upcoming}, category: c).map((b) => b.id).toList();
    expect(ids(Category.all), ['H1', 'H2', 'F1']);
    expect(ids(Category.hourly), ['H1', 'H2']);
    expect(ids(Category.fullDay), ['F1']);
  });

  test('filters work together, and full-day details are read', () {
    final all = [_b('H1'), _b('H2', pay: 'Pending'), _b('F1', fullDay: true), _b('H3', day: '2026-12-07')];
    final r = applyFilters(all,
        statuses: {Status.upcoming}, category: Category.hourly, day: DateTime(2026, 12, 5), payment: 'paid');
    expect(r.map((b) => b.id), ['H1']);
    expect(applyFilters(all, statuses: {Status.completed}, query: 'f1').map((b) => b.id), ['F1']); // search looks in every tab
    final f = all[2];
    expect(f.fullDay, isTrue);
    expect(f.lateCheckOut, DateTime(2026, 12, 6, 13));
    expect(isFullDayType('Full Day Stay') && isFullDayType('fullday') && !isFullDayType('hourly'), isTrue);
  });

  testWidgets('Scenario D: turning a service off warns and keeps bookings', (t) async {
    final previous = api;
    api = SampleApi();
    addTearDown(() => api = previous);
    await t.pumpWidget(const MaterialApp(home: ServicesScreen()));
    await t.pumpAndSettle();
    await t.tap(find.text('Turn off').last); // Full Day Stay
    await t.pumpAndSettle();
    expect(find.text(deactivationWarning), findsOneWidget);
    expect(find.textContaining('1 upcoming Full Day Stay booking will still go ahead'), findsOneWidget);
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(Offered.fromServices(await getMap('/api/partner/services')).fullDay, isFalse);
    expect((await getBookings()).where((b) => b.fullDay).length, 1); // the booking is still there
  });
}
