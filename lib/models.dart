import 'dart:convert';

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
  final String paymentMethod, idProof, specialRequests;

  /// Full Day Stay (otherwise Hourly Stay), with optional early check-in / late check-out.
  final bool fullDay;

  /// Day Use: 9 AM to 9 PM, or 9 PM to 9 AM.
  final bool dayUse;
  final DateTime? earlyCheckIn, lateCheckOut;
  final List<(String, DateTime?)> timeline;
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
    this.paymentMethod = '',
    this.idProof = '',
    this.specialRequests = '',
    this.timeline = const [],
    this.fullDay = false,
    this.dayUse = false,
    this.earlyCheckIn,
    this.lateCheckOut,
  });

  factory Booking.fromJson(Map<String, dynamic> r) {
    final pb = r['price_breakdown'] is Map ? r['price_breakdown'] as Map : const {};
    final checkIn = _date(r['check_in']) ?? _date(r['date']);
    final hours = _num(r['duration']);
    final fullDay = isFullDayType(r['stay_type'] ?? r['booking_type'] ?? r['category']);
    // Older Day Use bookings are stored as hourly with 12 hours.
    final dayUse = !fullDay && (r['stay_type'] == 'dayuse' || hours == 12);
    return Booking(
      id: '${r['id'] ?? r['reference'] ?? ''}',
      reference: '${r['reference'] ?? r['id'] ?? ''}',
      guest: '${r['guest_name'] ?? r['customer_name'] ?? 'Guest'}',
      phone: '${r['guest_phone'] ?? r['customer_phone'] ?? ''}',
      stayLabel: fullDay ? 'Full day' : dayUse ? 'Day Use' : (hours > 0 ? '${hours.round()} hrs' : '—'),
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
      paymentMethod: '${r['payment_method'] ?? r['payment_method_type'] ?? ''}',
      idProof: '${r['id_proof'] ?? r['idProof'] ?? ''}',
      specialRequests: '${r['special_requests'] ?? r['specialRequests'] ?? ''}',
      timeline: _timeline(r),
      fullDay: fullDay,
      dayUse: dayUse,
      earlyCheckIn: _date(r['early_checkin_time'] ?? r['early_check_in'] ?? r['earlyCheckIn']),
      lateCheckOut: _date(r['late_checkout_time'] ?? r['late_check_out'] ?? r['lateCheckOut']),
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
        paymentMethod: paymentMethod,
        idProof: idProof,
        specialRequests: specialRequests,
        timeline: timeline,
        fullDay: fullDay,
        dayUse: dayUse,
        earlyCheckIn: earlyCheckIn,
        lateCheckOut: lateCheckOut,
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


const _events = {
  'created': 'Booked', 'booked': 'Booked', 'confirm': 'Confirmed', 'approve': 'Confirmed', 'checkin': 'Checked in',
  'check_in': 'Checked in', 'checkout': 'Checked out', 'check_out': 'Checked out', 'cancel': 'Cancelled',
};

String _eventLabel(String raw) {
  final k = raw.toLowerCase().replaceAll(' ', '_');
  for (final e in _events.entries) {
    if (k.contains(e.key)) return e.value;
  }
  return raw.isEmpty ? 'Update' : raw[0].toUpperCase() + raw.substring(1).replaceAll('_', ' ');
}

/// What happened to a booking, oldest first: from the server's timeline, or from its time stamps.
List<(String, DateTime?)> _timeline(Map<String, dynamic> r) {
  var raw = r['timeline'];
  if (raw is String) {
    try {
      raw = jsonDecode(raw);
    } catch (_) {
      raw = null;
    }
  }
  final out = <(String, DateTime?)>[];
  if (raw is List) {
    for (final e in raw) {
      if (e is Map) out.add((_eventLabel('${e['action'] ?? e['event'] ?? e['status'] ?? ''}'), _date(e['at'] ?? e['time'] ?? e['created_at'])));
    }
  }
  if (out.isEmpty) {
    for (final (label, key) in const [('Booked', 'created_at'), ('Checked in', 'check_in_time'), ('Checked out', 'check_out_time')]) {
      final at = _date(r[key]);
      if (at != null) out.add((label, at));
    }
  }
  return out;
}


/// The server's name for a full-day booking ("fullday", "full_day", "FULL_DAY", "Full Day Stay"…).
bool isFullDayType(Object? v) => '${v ?? ''}'.toLowerCase().replaceAll(RegExp('[^a-z]'), '').startsWith('fullday');
