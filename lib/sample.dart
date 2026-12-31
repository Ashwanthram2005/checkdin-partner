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
        'check_in_opens_at': _at(start - 12),
        'price_breakdown': {'base': amount, 'payAtHotel': pay == 'Paid' ? 0 : amount},
        'paid_amount': pay == 'Paid' ? amount : 0,
      };

  late final List<Map<String, Object?>> _bookings = [
    {..._b('SAMPLE-101', 'Sample Guest A', 'confirmed', 1, 3, 849, 'Paid'), 'guest_phone_masked': '+91 90000 0••••'},
    _b('SAMPLE-102', 'Sample Guest B', 'confirmed', 5, 6, 1299, 'Pending'),
    {
      ..._b('SAMPLE-103', 'Sample Guest C', 'checked_in', -2, 9, 1699, 'Paid'),
      'extension_status': 'Requested',
      'extension_extra_hours': 1,
      'extension_amount': 200,
      'extension_check_out': _at(8),
      'guest_phone': '9000000003',
      'extension_requested_at': DateTime.now().toIso8601String(),
    },
    _b('SAMPLE-104', 'Sample Guest D', 'checked_out', -30, 12, 1899, 'Paid'),
    _b('SAMPLE-105', 'Sample Guest E', 'cancelled', -52, 3, 799, 'Refunded'),
    {
      ..._b('SAMPLE-106', 'Sample Guest F', 'confirmed', 26, 23, 2499, 'Paid'),
      'stay_type': 'fullday',
      'price_breakdown': {'base': 2499, 'lateHours': 2, 'lateTime': '13:00'},
    },
    {..._b('SAMPLE-107', 'Sample Walk-in', 'confirmed', 6, 3, 0, 'External'), 'source': 'walk_in'},
    _b('SAMPLE-108', 'Sample Guest H', 'awaiting_payment', 7, 3, 849, 'Pending'),
  ];

  final Map<String, Object?> _pricing = {
    'price_3h': 799, 'price_6h': 1199, 'price_9h': 1599, 'price_12h': 1899, 'price_fullday': 2499, //
    'extra_hour': 200, 'active_12h': false,
  };

  /// Which stay types are on. Day Use starts off, so turning one on can be tried too.
  final Map<String, bool> _services = {'hourly': true, 'fullday': true, 'dayuse': false};
  Map<String, Object?> _service(String s) => {'service': s, 'enabled': _services[s], 'needsPrice': false};

  final Map<String, Object?> _room = {'id': 'room1', 'name': 'Deluxe Room', 'pricePerNight': 2499, 'active': true};

  static String _day(int add) => _at(24 * add).split('T').first;

  /// Days from today to this week's Monday.
  static final int _mon = 1 - DateTime.now().weekday;

  static final Map<String, Object?> _revenue = {
    'summary': {'today': 849, 'month': 18640, 'rangeRevenue': 6420, 'rangeEarnings': 6420},
    'bookings': {'totals': {'total': 7, 'completed': 5, 'cancelled': 1}},
    'occupancy': {'range': 42},
    'durations': [
      {'label': '3 hours', 'bookings': 4, 'revenue': 3196},
      {'label': '6 hours', 'bookings': 2, 'revenue': 2398},
      {'label': 'Full day', 'bookings': 1, 'revenue': 2499},
    ],
    'payouts': {
      'pending': 5640, 'held': 5640, 'waiting': 0, 'releasedThisMonth': 12200, //
      'weekly': {
        'late': 0,
        'dates': {'SAMPLE-104': _day(_mon + 9)},
        'payouts': [
          if (_mon > -2) {'date': _day(_mon + 2), 'from': _day(_mon - 7), 'to': _day(_mon - 1), 'amount': 3741, 'open': false},
          {'date': _day(_mon + 9), 'from': _day(_mon), 'to': _day(_mon + 6), 'amount': 1899, 'open': true},
        ],
      },
      'extensionTransfers': {'waiting': 0, 'held': 200, 'released': 600},
      'cancellationShare': {'waiting': 0, 'paid': 799},
      'bookingFee': {
        'state': 'offer', 'startsOn': null, 'gstPercent': 18, //
        'fees': [
          {'label': 'Hourly', 'fee': 49},
          {'label': 'Day Use', 'fee': 79},
          {'label': 'Full Day', 'fee': 99},
        ],
      },
      'rows': [
        {'reference': 'SAMPLE-104', 'date': _day(-1), 'amount': 1899, 'transferStatus': 'HELD'},
        {'reference': 'SAMPLE-099', 'date': _day(-10), 'amount': 1299, 'transferStatus': 'RELEASED'},
      ],
    },
  };

  final Map<String, Object?> _settings = {
    'name': 'Sample Hotel',
    'rooms': 5,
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

  static Map<String, Object?> _said(String author, String role, String body, {int hours = 0, bool read = true}) => {
        'id': 's${_ids++}', 'author': author, 'role': role, 'body': body, 'at': '', 'ts': _at(hours), 'read': read, //
      };
  static int _ids = 1;

  final List<Map<String, Object?>> _support = [
    {
      'id': 'c1', 'reference': 'SUP-SAMPLE1', 'category': 'Payout Issue', 'status': 'In Progress', 'priority': 'Normal', //
      'messages': <Map<String, Object?>>[
        _said('Sample user', 'Requester', 'Please tell me how to change the bank account.', hours: -27),
        _said('Sample agent', 'Agent', 'The owner can change it on the partner website, under Payouts.', hours: -1, read: false),
      ],
    },
    {
      'id': 'c2', 'reference': 'SUP-SAMPLE2', 'category': 'Technical Issue', 'status': 'Resolved', 'priority': 'Normal', //
      'messages': <Map<String, Object?>>[
        // An old message: only the time as text.
        {'id': 'old', 'author': 'Sample user', 'role': 'Requester', 'body': 'The photos do not load.', 'at': '2 Dec 2026, 14:05', 'ts': null, 'read': true},
        _said('Sample agent', 'Agent', 'This is fixed now. Please try again.', hours: -200),
      ],
    },
  ];
  final Map<String, Object> _answers = {}; // by Idempotency-Key, like the server

  Map<String, Object?> _supportView(Map<String, Object?> c) => {
        ...c,
        'unread': (c['messages'] as List).where((m) => m['role'] == 'Agent' && m['read'] != true).length,
        'messages': [for (final m in c['messages'] as List) {...m as Map<String, Object?>}],
      };

  Object _supportChat(List<String> parts, String method, Map<dynamic, dynamic> data, String? key) {
    if (parts.length <= 4 && method == 'GET') return {'data': [for (final c in _support) _supportView(c)]};
    if (key != null && _answers[key] != null) return _answers[key]!;
    final Object answer;
    if (parts.length <= 4) {
      final n = _support.length + 1;
      _support.insert(0, {
        'id': 'c$n', 'reference': 'SUP-SAMPLE$n', 'category': data['category'], 'status': 'Open', 'priority': data['priority'], //
        'bookingReference': data['bookingReference'],
        'messages': <Map<String, Object?>>[_said(session.name, 'Requester', '${data['description']}', read: false)],
      });
      answer = {'id': 'c$n', 'reference': 'SUP-SAMPLE$n'};
    } else {
      final chat = _support.firstWhere((c) => c['id'] == parts[4], orElse: () => throw const ApiError('Chat not found', 404));
      final messages = chat['messages'] as List<Map<String, Object?>>;
      if (method == 'GET') {
        for (final m in messages) {
          m['read'] = true;
        }
        return _supportView(chat);
      }
      messages.add(_said(session.name, 'Requester', '${data['body']}', read: false));
      if (chat['status'] == 'Resolved') chat['status'] = 'Open';
      answer = _supportView(chat);
    }
    if (key != null) _answers[key] = answer;
    return answer;
  }

  Object _chat(String path, String method, Map<dynamic, dynamic> data) {
    final parts = path.split('/');
    if (parts.length <= 4) {
      return [
        for (final b in _bookings.where((b) => b['status'] != 'awaiting_payment'))
          () {
            final last = (_threads[b['id']] ?? const []).lastOrNull;
            return {
              'id': b['id'],
              'guest_name': b['guest_name'],
              'last_body': last?['body'],
              'last_sender': last?['sender'],
              'last_at': last?['created_at'],
              'unread': last?['sender'] == 'guest' ? 1 : 0,
            };
          }()
      ];
    }
    final thread = _threads.putIfAbsent(Uri.decodeComponent(parts[4]), () => []);
    if (method == 'POST') {
      thread.add({'id': 'm${thread.length + 10}', 'sender': 'hotel', 'body': data['body'], 'created_at': DateTime.now().toIso8601String()});
      return {'ok': true};
    }
    return {'data': thread, 'chat': {'open': true}};
  }

  @override
  Future<dynamic> request(String path, {String method = 'GET', Object? body, bool auth = true, String? idempotencyKey}) async {
    final data = body is Map ? body : const {};
    final service = Uri.parse(path).queryParameters['service'];
    path = path.split('?').first;
    final parts = path.split('/');
    if (path.startsWith('/api/partner/messages')) return _chat(path, method, data);
    if (path.startsWith('/api/partner/support')) return _supportChat(parts, method, data, idempotencyKey);
    if (method == 'GET') {
      if (path.endsWith('/bookings') || path.endsWith('/extensions')) return _bookings;
      if (path.endsWith('/availability')) {
        final now = DateTime.now();
        return [
          for (var i = 0; i < 5; i++)
            () {
              final d = DateTime(now.year, now.month, now.day + i);
              final key = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
              return _rooms[key] ?? {
                'date': key, 'allocated': 0, 'occupied': i < 2 ? 2 - i : 0, 'external': i == 0 ? 1 : 0, 'blocked': i == 3 ? 1 : 0, //
                'sellable': 5 - (i < 2 ? 2 - i : 0) - (i == 3 ? 1 : 0),
              };
            }()
        ];
      }
      if (path.endsWith('/daily-summary')) {
        final now = DateTime.now();
        bool today(Object? t) => DateTime.parse('$t').difference(DateTime(now.year, now.month, now.day)).inHours < 24;
        return {
          'arrivals': {
            'data': [for (final b in _bookings) if (b['status'] == 'confirmed' && (b['id'] == 'SAMPLE-101' || today(b['check_in']))) b]
          },
          'inHouse': {'count': _bookings.where((b) => b['status'] == 'checked_in').length},
        };
      }
      if (path.endsWith('/revenue')) return _revenue;
      if (path.endsWith('/services')) return {'services': [_service('hourly'), _service('fullday')], 'dayUse': _service('dayuse')};
      if (path.endsWith('/impact')) return {'count': service == 'fullday' ? 1 : service == 'hourly' ? 3 : 0};
      if (path.endsWith('/room-types')) return [_room];
      if (path.endsWith('/audit-log')) {
        return [
          {'action': 'Guest checked in', 'actor': 'Sample user', 'time': _at(-2)}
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
      return <Object>[]; // extensions, notes
    }
    if (path.endsWith('/settings')) _settings.addAll(Map<String, Object?>.from(data));
    if (path.endsWith('/services')) {
      if (data['enabled'] == false && _services.values.where((on) => on).length == 1) {
        throw const ApiError('Keep at least one stay type on. To stop all new bookings for a while, pause bookings instead.', 409, 'LAST_SERVICE');
      }
      _services['${data['service']}'] = data['enabled'] == true;
      if (data['service'] == 'dayuse') _pricing['active_12h'] = data['enabled'];
    }
    if (path.contains('/room-types/')) _room.addAll(Map<String, Object?>.from(data));
    if (path.contains('/external-bookings/')) _bookings.removeWhere((b) => b['id'] == parts[4]);
    if (path.endsWith('/pricing')) _pricing.addAll(Map<String, Object?>.from(data));
    if (parts.length > 4 && parts[3] == 'availability') {
      final offered = (data['allocated'] as int) > 0 ? data['allocated'] as int : 5;
      _rooms[parts[4]] = {'date': parts[4], 'occupied': 0, ...Map<String, Object?>.from(data), 'sellable': offered - (data['blocked'] as int)};
    }
    if (parts.length > 4 && parts[3] == 'bookings') {
      final b = _bookings.firstWhere((x) => x['id'] == parts[4], orElse: () => <String, Object?>{});
      if (path.endsWith('/checkin')) {
        if (data['method'] == 'phone_last4') {
          if (data['phoneLast4'] != '1234') {
            throw const ApiError("These digits don't match the booking. In sample mode, use 1234.", 400, 'PHONE_DIGITS_MISMATCH');
          }
        } else if (data['otp'] != '1234') {
          throw const ApiError('Wrong OTP. In sample mode, use 1234.', 400, 'OTP_INVALID');
        }
        b['status'] = 'checked_in';
      }
      if (path.endsWith('/checkout')) b['status'] = 'checked_out';
      if (path.endsWith('/cancel')) {
        if (!cancelReasons.containsKey(data['reason'])) throw const ApiError('Choose a cancellation reason.', 400);
        b['status'] = 'cancelled';
      }
      if (path.endsWith('/approve')) {
        b['extension_status'] = 'Approved';
        b['extension_payment_status'] = 'pending';
        return {'payment_required': true};
      }
      if (path.endsWith('/reject')) b['extension_status'] = 'Rejected';
    }
    return <String, Object>{};
  }
}
