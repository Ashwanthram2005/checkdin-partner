import 'models.dart';

/// The booking categories a hotel offers, read from its pricing switches:
/// Hourly Stay if any of the 3/6/9/12-hour slots is on and priced, Full Day Stay if full day is.
class Offered {
  final bool hourly, fullDay;
  const Offered({required this.hourly, required this.fullDay});

  static const hourlyKeys = [('price_3h', 'active_3h'), ('price_6h', 'active_6h'), ('price_9h', 'active_9h'), ('price_12h', 'active_12h')];
  static const fullDayKeys = ('price_fullday', 'active_fullday');

  static bool _on(Map<String, dynamic> p, (String, String) k) =>
      p[k.$2] != false && p[k.$2] != 0 && (num.tryParse('${p[k.$1] ?? 0}') ?? 0) > 0;

  factory Offered.fromPricing(Map<String, dynamic> p) =>
      Offered(hourly: hourlyKeys.any((k) => _on(p, k)), fullDay: _on(p, fullDayKeys));

  /// Used only when the pricing could not be read: what the bookings themselves show.
  factory Offered.fromBookings(List<Booking> all) =>
      Offered(hourly: all.isEmpty || all.any((b) => !b.fullDay), fullDay: all.any((b) => b.fullDay));
}

enum Category {
  all('All bookings'),
  hourly('Hourly Stay'),
  fullDay('Full Day Stay');

  final String label;
  const Category(this.label);

  bool matches(Booking b) => switch (this) {
        Category.all => true,
        Category.hourly => !b.fullDay,
        Category.fullDay => b.fullDay,
      };
}

/// Filters to show: All, plus only the categories the hotel offers.
List<Category> categoriesFor(Offered o) => [
      Category.all,
      if (o.hourly) Category.hourly,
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
