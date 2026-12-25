import 'models.dart';

/// The booking categories a hotel offers, as the server's stay type switches say.
class Offered {
  final bool hourly, dayUse, fullDay;
  const Offered({required this.hourly, required this.dayUse, required this.fullDay});

  /// From GET /api/partner/services.
  factory Offered.fromServices(Map<String, dynamic> d) {
    final on = {
      for (final s in [...(d['services'] as List? ?? const []), d['dayUse']])
        if (s is Map && s['enabled'] == true) s['service'],
    };
    return Offered(hourly: on.contains('hourly'), dayUse: on.contains('dayuse'), fullDay: on.contains('fullday'));
  }

  /// Used only when the switches could not be read: what the bookings themselves show.
  factory Offered.fromBookings(List<Booking> all) => Offered(
        hourly: all.isEmpty || all.any(Category.hourly.matches),
        dayUse: all.any((b) => b.dayUse),
        fullDay: all.any((b) => b.fullDay),
      );
}

enum Category {
  all('All bookings'),
  hourly('Hourly Stay'),
  dayUse('Day Use'),
  fullDay('Full Day Stay');

  final String label;
  const Category(this.label);

  bool matches(Booking b) => switch (this) {
        Category.all => true,
        Category.hourly => !b.fullDay && !b.dayUse,
        Category.dayUse => b.dayUse,
        Category.fullDay => b.fullDay,
      };
}

/// Filters to show: All, plus only the categories the hotel offers.
List<Category> categoriesFor(Offered o) => [
      Category.all,
      if (o.hourly) Category.hourly,
      if (o.dayUse) Category.dayUse,
      if (o.fullDay) Category.fullDay,
    ];

/// All the bookings filters together. Search looks through every status tab.
List<Booking> applyFilters(
  List<Booking> all, {
  required Set<Status> statuses,
  Category category = Category.all,
  String query = '',
  DateTime? day,
  String? payment,
}) {
  final q = query.trim().toLowerCase();
  return all.where((b) {
    if (q.isEmpty ? !statuses.contains(b.status) : !(b.guest.toLowerCase().contains(q) || b.reference.toLowerCase().contains(q) || b.phone.contains(q))) {
      return false;
    }
    if (!category.matches(b)) return false;
    if (day != null) {
      final c = b.checkIn;
      if (c == null || c.year != day.year || c.month != day.month || c.day != day.day) return false;
    }
    if (payment != null && b.paymentStatus.toLowerCase() != payment.toLowerCase()) return false;
    return true;
  }).toList();
}
