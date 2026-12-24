import 'api.dart';

/// Made-up data so the app can be tried without a hotel login.
class SampleApi extends PartnerApi {
  @override
  Session get session => const Session(token: '', name: 'Sample user', hotelId: 'SAMPLE', roleId: 'prole1', userId: 'u1');

  static String _at(int hours) {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day, n.hour).add(Duration(hours: hours)).toIso8601String();
  }

  static Map<String, Object?> _b(String ref, String guest, String status, int start, int len, int amount, String pay) => {
        'id': ref,
        'reference': ref,
        'guest_name': guest,
        'status': status,
        'check_in': _at(start),
        'duration': len,
        'guests': 2,
        'rooms': 1,
        'amount': amount,
        'payment_status': pay,
        'created_at': _at(start - 20),
        'price_breakdown': {'base': amount, 'payAtHotel': pay == 'Paid' ? 0 : amount},
        'paid_amount': pay == 'Paid' ? amount : 0,
      };

  late final List<Map<String, Object?>> _bookings = [
    _b('SAMPLE-101', 'Sample Guest A', 'confirmed', 1, 3, 849, 'Paid'),
    _b('SAMPLE-102', 'Sample Guest B', 'confirmed', 5, 6, 1299, 'Pending'),
    {
      ..._b('SAMPLE-103', 'Sample Guest C', 'checked_in', -2, 9, 1699, 'Paid'),
      'extension_status': 'Requested',
      'extension_extra_hours': 1,
      'extension_amount': 200,
      'extension_requested_at': DateTime.now().toIso8601String(),
    },
    _b('SAMPLE-104', 'Sample Guest D', 'checked_out', -30, 12, 1899, 'Paid'),
    _b('SAMPLE-105', 'Sample Guest E', 'cancelled', -52, 3, 799, 'Refunded'),
    {
      ..._b('SAMPLE-106', 'Sample Guest F', 'confirmed', 26, 23, 2499, 'Paid'),
      'stay_type': 'fullday',
      'late_checkout_time': _at(26 + 25),
    },
  ];

  final Map<String, Object?> _pricing = {
    'price_3h': 799, 'price_6h': 1199, 'price_9h': 1599, 'price_12h': 1899, 'price_fullday': 2499, //
    'extra_hour': 200, 'weekend_surcharge': 10,
  };

  final Map<String, Object?> _settings = {
    'name': 'Sample Hotel',
    'address': '1 Sample Street',
    'city': 'Chennai',
    'state': 'Tamil Nadu',
    'pincode': '600000',
    'description': 'A sample property.',
    'contactPhone': '',
    'contactEmail': '',
    'mapsUrl': '',
    'pauseBookings': false,
    'amenities': ['Free Wi-Fi', 'Air Conditioning'],
    'images': <Object>[],
    'banking': {'bankName': 'Sample Bank', 'accountLast4': '0000', 'status': 'Verified', 'panStatus': 'Verified', 'gstStatus': 'Pending'},
  };

  final Map<String, List<Map<String, Object?>>> _threads = {
    'SAMPLE-103': [
      {'id': 'm1', 'sender': 'guest', 'body': 'Hi, can I get an extra towel please?', 'created_at': _at(-1)},
    ],
  };

  final Map<String, Map<String, Object?>> _rooms = {};

  Object _chat(String path, String method, Map<dynamic, dynamic> data) {
    final parts = path.split('/');
    if (parts.length <= 4) {
      return [
        for (final e in _threads.entries.where((e) => e.value.isNotEmpty))
          {
            'booking_id': e.key,
            'guest_name': _bookings.firstWhere((b) => b['id'] == e.key)['guest_name'],
            'last_message': e.value.last['body'],
            'last_sender': e.value.last['sender'],
            'last_at': e.value.last['created_at'],
            'unread': e.value.last['sender'] == 'guest' ? 1 : 0,
          }
      ];
    }
    final thread = _threads.putIfAbsent(Uri.decodeComponent(parts[4]), () => []);
    if (method == 'POST') {
      thread.add({'id': 'm${thread.length + 10}', 'sender': 'partner', 'body': data['body'], 'created_at': DateTime.now().toIso8601String()});
      return {'ok': true};
    }
    return thread;
  }

  @override
  Future<dynamic> request(String path, {String method = 'GET', Object? body, bool auth = true}) async {
    final data = body is Map ? body : const {};
    path = path.split('?').first;
    final parts = path.split('/');
    if (path.startsWith('/api/partner/messages')) return _chat(path, method, data);
    if (method == 'GET') {
      if (path.endsWith('/bookings') || path.endsWith('/extensions')) return _bookings;
      if (path.endsWith('/availability')) {
        final now = DateTime.now();
        return [
          for (var i = 0; i < 7; i++)
            () {
              final d = DateTime(now.year, now.month, now.day + i);
              final key = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
              return _rooms[key] ?? {'date': key, 'allocated': 5, 'booked': i < 2 ? 2 - i : 0, 'blocked': i == 3 ? 1 : 0};
            }()
        ];
      }
      if (path.endsWith('/settings')) return _settings;
      if (path.endsWith('/pricing')) return _pricing;
      if (path.endsWith('/reviews')) {
        return [
          {'id': 'r1', 'customer_name': 'Sample Guest D', 'rating': 4, 'body': 'Clean room, quick check-in.', 'created_at': _at(-20)}
        ];
      }
      if (path.endsWith('/staff')) {
        return [
          {'id': 'u1', 'name': 'Sample user', 'roleName': 'Owner', 'active': true}
        ];
      }
      return <Object>[]; // availability, rules, payouts, tickets, activity log
    }
    if (path.endsWith('/settings')) _settings.addAll(Map<String, Object?>.from(data));
    if (path.endsWith('/pricing')) _pricing.addAll(Map<String, Object?>.from(data));
    if (parts.length > 4 && parts[3] == 'availability') _rooms[parts[4]] = {'date': parts[4], 'booked': 0, ...Map<String, Object?>.from(data)};
    if (parts.length > 4 && parts[3] == 'bookings') {
      final b = _bookings.firstWhere((x) => x['id'] == parts[4], orElse: () => <String, Object?>{});
      if (path.endsWith('/checkin')) {
        if (data['otp'] != '1234') throw const ApiError('Wrong code. In sample mode, use 1234.');
        b['status'] = 'checked_in';
      }
      if (path.endsWith('/checkout')) b['status'] = 'checked_out';
      if (path.endsWith('/cancel')) {
        if (!cancelReasons.containsKey(data['reason'])) throw const ApiError('Choose a cancellation reason.', 400);
        b['status'] = 'cancelled';
      }
      if (path.endsWith('/approve')) b['extension_status'] = 'Approved';
      if (path.endsWith('/reject')) b['extension_status'] = 'Rejected';
    }
    if (path.endsWith('/otp/verify')) return {'challengeToken': 'sample'};
    return <String, Object>{};
  }
}
