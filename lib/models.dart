enum Status { upcoming, checkedIn, completed, cancelled, expired, noShow }

extension StatusLabel on Status {
  String get label => switch (this) {
        Status.upcoming => 'Upcoming',
        Status.checkedIn => 'Checked in',
        Status.completed => 'Completed',
        Status.cancelled => 'Cancelled',
        Status.expired => 'Expired',
        Status.noShow => 'No show',
      };
}

/// Same grouping the partner portal uses for the raw server status.
Status mapStatus(Object? raw) {
  final t = '${raw ?? ''}'.toLowerCase();
  if (t.contains('cancel') || t.contains('reject')) return Status.cancelled;
  if (t.contains('expired')) return Status.expired;
  if (t.contains('no_show') || t.contains('no-show') || t.contains('no show')) return Status.noShow;
  if (t.contains('checked_out') || t.contains('checked out') || t == 'completed') return Status.completed;
  if (t.contains('checked_in') || t.contains('checked in')) return Status.checkedIn;
  return Status.upcoming;
}

double _num(Object? v, [double d = 0]) => v == null ? d : (double.tryParse('$v') ?? d);

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

/// A guest asking to stay longer.
class Extension {
  final String status, reason;
  final int hours;
  final double amount;
  final DateTime? requestedAt;
  const Extension({required this.status, required this.hours, required this.amount, this.requestedAt, this.reason = ''});
  bool get pending => status == 'Requested';

  /// The hotel has 5 minutes to answer.
  Duration? get timeLeft => requestedAt?.add(const Duration(minutes: 5)).difference(DateTime.now());
}

class Booking {
  final String id, reference, guest, phone, stayLabel, paymentStatus;
  final int guests, rooms;
  final DateTime? checkIn, checkOut;
  final Status status;
  final double amount, paid, payAtHotel, base;
  final DateTime? createdAt;
  final Extension? extension;

  const Booking({
    required this.id,
    required this.reference,
    required this.guest,
    required this.phone,
    required this.stayLabel,
    required this.paymentStatus,
    required this.guests,
    required this.rooms,
    required this.checkIn,
    required this.checkOut,
    required this.status,
    required this.amount,
    required this.paid,
    required this.payAtHotel,
    this.base = 0,
    this.createdAt,
    this.extension,
  });

  factory Booking.fromJson(Map<String, dynamic> r) {
    final pb = r['price_breakdown'] is Map ? r['price_breakdown'] as Map : const {};
    final checkIn = _date(r['check_in']) ?? _date(r['date']);
    final hours = _num(r['duration']);
    final fullDay = r['stay_type'] == 'fullday';
    return Booking(
      id: '${r['id'] ?? r['reference'] ?? ''}',
      reference: '${r['reference'] ?? r['id'] ?? ''}',
      guest: '${r['guest_name'] ?? r['customer_name'] ?? 'Guest'}',
      phone: '${r['guest_phone'] ?? r['customer_phone'] ?? ''}',
      stayLabel: fullDay ? 'Full day' : (hours > 0 ? '${hours.round()} hrs' : '—'),
      paymentStatus: '${r['payment_status'] ?? ''}',
      guests: _num(r['guests'], 1).round(),
      rooms: _num(r['rooms'], 1).round(),
      checkIn: checkIn,
      checkOut: _date(r['check_out']) ??
          (checkIn != null && hours > 0 ? checkIn.add(Duration(minutes: (hours * 60).round())) : null),
      status: mapStatus(r['status']),
      amount: _num(r['amount'], _num(pb['total'])),
      paid: _num(r['paid_amount'], _num(pb['paidNow'])),
      payAtHotel: _num(pb['payAtHotel']),
      base: _num(pb['base'], _num(pb['unitPrice'], _num(r['amount'], _num(pb['total'])))),
      createdAt: _date(r['created_at']),
      extension: r['extension_status'] == null
          ? null
          : Extension(
              status: '${r['extension_status']}',
              hours: _num(r['extension_extra_hours'], 1).round(),
              amount: _num(r['extension_amount']),
              requestedAt: _date(r['extension_requested_at']),
              reason: '${r['extension_rejection_reason'] ?? ''}',
            ),
    );
  }

  Booking copyWith({Status? status}) => Booking(
        id: id,
        reference: reference,
        guest: guest,
        phone: phone,
        stayLabel: stayLabel,
        paymentStatus: paymentStatus,
        guests: guests,
        rooms: rooms,
        checkIn: checkIn,
        checkOut: checkOut,
        status: status ?? this.status,
        amount: amount,
        paid: paid,
        payAtHotel: payAtHotel,
        base: base,
        createdAt: createdAt,
        extension: extension,
      );
}

class AccountUser {
  final String id, name, role, hotelName;
  const AccountUser({required this.id, required this.name, this.role = '', this.hotelName = ''});
  factory AccountUser.fromJson(Map<String, dynamic> j) => AccountUser(
        id: '${j['id']}',
        name: '${j['name'] ?? 'User'}',
        role: '${j['role_id'] ?? ''}',
        hotelName: '${j['hotel_name'] ?? ''}',
      );
}
