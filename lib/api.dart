import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'models.dart';
import 'sample.dart';

const _baseUrl = String.fromEnvironment('API_URL', defaultValue: 'https://checkdin-back--checkdin-gbv.asia-east1.hosted.app');

/// True after two requests in a row could not reach the server.
final offline = ValueNotifier<bool>(false);
int _failures = 0;

/// [message] is safe to show to hotel staff.
class ApiError implements Exception {
  final String message;
  final int status;

  /// The server's name for the problem, for example 'TOO_MANY_ATTEMPTS'. Empty when it sent none.
  final String code;
  const ApiError(this.message, [this.status = 0, this.code = '']);
  @override
  String toString() => message;
}

class Session {
  final String token, name, hotelId, roleId, userId;
  const Session({required this.token, required this.name, required this.hotelId, this.roleId = '', this.userId = ''});

  Map<String, String> toJson() => {'token': token, 'name': name, 'hotelId': hotelId, 'roleId': roleId, 'userId': userId};
  factory Session.fromJson(Map<String, dynamic> j) => Session(
        token: '${j['token']}',
        name: '${j['name'] ?? ''}',
        hotelId: '${j['hotelId'] ?? ''}',
        roleId: '${j['roleId'] ?? ''}',
        userId: '${j['userId'] ?? ''}',
      );
}

/// What each role may do, as in the partner portal's role table.
/// bookings = view · accept = accept bookings, approve extensions · reject = reject or cancel
/// guests = guest details and chat · availability = pause, block, allocate
/// listing = photos, logo, profile · finance = revenue and payouts.
/// Payouts and bank changes are owner-only (see [PartnerApi.isOwner]).
const _manager = [
  'bookings', 'accept', 'reject', 'checkin', 'checkout', 'guests', 'availability', //
  'listing', 'pricing', 'reviews', 'finance', 'reports',
];
const _permissions = <String, List<String>>{
  'prole1': ['all'], // Owner
  'prole2': _manager, // Manager
  'prole3': ['bookings', 'accept', 'reject', 'checkin', 'checkout', 'guests'], // Receptionist
  'prole4': ['bookings', 'availability'], // Housekeeping
  'prole5': ['bookings', 'guests', 'finance', 'reports'], // Night Auditor
};

/// One door to the server, so sample mode only has to replace [request].
abstract class PartnerApi {
  Session get session;
  Future<dynamic> request(String path, {String method, Object? body, bool auth, String? idempotencyKey});

  bool can(String permission) {
    final p = _permissions[session.roleId] ?? const <String>[]; // like the server: an unknown role may do nothing
    return p.contains('all') || p.contains(permission);
  }

  bool get isOwner => session.roleId == 'prole1';
}

/// The real Checkdin server (same endpoints as the partner portal).
class HttpApi extends PartnerApi {
  static const _store = FlutterSecureStorage();
  Session? _session;

  /// Called when the server says the login is no longer valid.
  void Function()? onExpired;

  @override
  Session get session => _session ?? const Session(token: '', name: '', hotelId: '');

  Future<bool> restore() async {
    try {
      final raw = await _store.read(key: 'session');
      if (raw == null) return false;
      _session = Session.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> save(Session s) async {
    _session = s;
    await _store.write(key: 'session', value: jsonEncode(s.toJson()));
  }

  Future<void> signOut() async {
    _session = null;
    await _store.delete(key: 'session');
  }

  @override
  Future<dynamic> request(String path, {String method = 'GET', Object? body, bool auth = true, String? idempotencyKey}) async {
    final req = http.Request(method, Uri.parse('$_baseUrl$path'));
    req.headers['Content-Type'] = 'application/json';
    if (auth && _session != null) req.headers['Authorization'] = 'Bearer ${_session!.token}';
    if (idempotencyKey != null) req.headers['Idempotency-Key'] = idempotencyKey;
    if (body != null) req.body = jsonEncode(body);
    http.Response res;
    try {
      // The hosted server can take a while to wake up, so the wait is generous.
      res = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 70)))
          .timeout(const Duration(seconds: 70));
    } on TimeoutException {
      _failed();
      throw const ApiError('The server took too long to answer. Please try again.');
    } catch (_) {
      _failed();
      throw const ApiError('Could not reach the server. Check your internet connection.');
    }
    _failures = 0;
    offline.value = false;
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      data = null;
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      if (res.statusCode == 401 && auth) {
        await signOut();
        onExpired?.call();
      }
      final msg = data is Map ? (data['message'] ?? data['error']) : null;
      throw ApiError('${msg ?? 'Something went wrong (HTTP ${res.statusCode}).'}', res.statusCode, data is Map ? '${data['code'] ?? ''}' : '');
    }
    return data;
  }

  void _failed() {
    if (++_failures >= 2) offline.value = true;
  }
}

final httpApi = HttpApi();
PartnerApi api = httpApi;
bool get sampleMode => api is SampleApi;

String _enc(String v) => Uri.encodeComponent(v);

/// The server sometimes wraps lists as { data: [...] }.
List<Map<String, dynamic>> asList(dynamic data) {
  final list = data is List ? data : (data is Map && data['data'] is List ? data['data'] as List : null);
  if (list == null) throw const ApiError('The server sent an unexpected answer.');
  return [for (final x in list) Map<String, dynamic>.from(x as Map)];
}

Map<String, dynamic> asMap(dynamic data) => data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};

Future<List<Map<String, dynamic>>> getList(String path) async => asList(await api.request(path));
Future<Map<String, dynamic>> getMap(String path) async => asMap(await api.request(path));
Future<Map<String, dynamic>> post(String path, [Object? body, String? idempotencyKey]) async =>
    asMap(await api.request(path, method: 'POST', body: body ?? const <String, Object>{}, idempotencyKey: idempotencyKey));
Future<void> put(String path, Object body) => api.request(path, method: 'PUT', body: body);

/// Keeps one Idempotency-Key per message, so a retry after a lost connection is never sent twice.
/// The server repeats its saved answer for a used key, so a changed or refused message needs a new one.
class RetryKey {
  static final _random = Random.secure();
  String? _key, _body;

  /// True when nobody knows if the message arrived: no answer came, or the server broke down.
  static bool unsure(Object e) => e is ApiError && (e.status == 0 || e.status >= 500 || e.code == 'IN_PROGRESS');

  /// The message did arrive after all, so the next one needs its own key.
  void arrived() => _key = null;

  Future<Map<String, dynamic>> send(String path, Map<String, Object?> body) async {
    final text = jsonEncode(body);
    if (_key == null || _body != text) {
      _key = [for (var i = 0; i < 16; i++) _random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
      _body = text;
    }
    try {
      final answer = await post(path, body, _key);
      _key = null;
      return answer;
    } on ApiError catch (e) {
      if (!unsure(e)) _key = null;
      rethrow;
    }
  }
}

Future<void> delete(String path) => api.request(path, method: 'DELETE');

// ── sign in ──
Future<List<AccountUser>> findUsers(String login, {required bool byEmail}) async {
  final data = asMap(await httpApi.request(byEmail ? '/api/auth/email/partner/users' : '/api/auth/login/partner',
      method: 'POST', body: byEmail ? {'email': login} : {'hotelId': login}, auth: false));
  final list = data['users'] is List ? data['users'] as List : const [];
  return [for (final u in list) AccountUser.fromJson(Map<String, dynamic>.from(u as Map))];
}

Future<void> signIn(String login, String userId, String password, {required bool byEmail}) async {
  final data = asMap(await httpApi.request(byEmail ? '/api/auth/email/partner/login' : '/api/auth/login/partner',
      method: 'POST',
      body: byEmail ? {'email': login, 'user_id': userId, 'password': password} : {'hotelId': login, 'userId': userId, 'userPassword': password},
      auth: false));
  if (data['token'] == null) throw const ApiError('Sign-in failed. Please try again.');
  final user = asMap(data['user']);
  await httpApi.save(Session(
    token: '${data['token']}',
    name: '${user['name'] ?? ''}',
    hotelId: '${user['hotel_id'] ?? ''}',
    roleId: '${user['role_id'] ?? ''}',
    userId: '${user['id'] ?? userId}',
  ));
}

// ── bookings ──
/// Every booking of the hotel. The server sends at most 100 at a time.
Future<List<Booking>> getBookings() async {
  final rows = <String, Map<String, dynamic>>{}; // by id: a new booking can push a row onto the next page
  for (var page = 1, pages = 1; page <= pages; page++) {
    final data = await api.request('/api/partner/bookings?page=$page&limit=100');
    for (final r in asList(data)) {
      rows['${r['id']}'] = r;
    }
    if (data is Map) pages = int.tryParse('${data['pages']}') ?? 1;
  }
  return [for (final r in rows.values) Booking.fromJson(r)];
}

Future<List<Booking>> getExtensions() async =>
    [for (final b in await getList('/api/partner/extensions')) Booking.fromJson(b)].where((b) => b.extension != null).toList();
Future<Map<String, dynamic>> sendCheckInOtp(String id) => post('/api/partner/bookings/${_enc(id)}/checkin/send-otp', {'purpose': 'checkin'});
Future<void> checkIn(String id, String otp) => post('/api/partner/bookings/${_enc(id)}/checkin', {'purpose': 'checkin', 'otp': otp});

/// For a guest who cannot find the OTP: the last 4 digits of the booking's mobile number, after the photo ID was checked.
Future<void> checkInWithPhone(String id, String last4) => post('/api/partner/bookings/${_enc(id)}/checkin',
    {'purpose': 'checkin', 'method': 'phone_last4', 'phoneLast4': last4, 'idChecked': true});
Future<void> checkOutBooking(String id) => post('/api/partner/bookings/${_enc(id)}/checkout', const <String, Object>{});

/// The only reasons the server accepts from a hotel. 'other' also needs a comment.
const cancelReasons = {
  'room_unavailable': 'Room not available',
  'maintenance': 'Maintenance or facility problem',
  'guest_request': 'Guest asked to cancel',
  'guest_unreachable': 'Could not reach the guest',
  'other': 'Other',
};
Future<void> cancelBooking(String id, String reason, {String comment = ''}) =>
    post('/api/partner/bookings/${_enc(id)}/cancel', {'reason': reason, if (comment.isNotEmpty) 'comment': comment});

/// Takes a walk-in or other-channel stay off the list. Checkdin bookings are cancelled with [cancelBooking].
Future<void> removeExternalBooking(String id) => post('/api/partner/external-bookings/${_enc(id)}/cancel');
Future<Map<String, dynamic>> approveExtension(String id) => post('/api/partner/bookings/${_enc(id)}/extension/approve');
Future<void> rejectExtension(String id, String reason) => post('/api/partner/bookings/${_enc(id)}/extension/reject', {'reason': reason});

// ── property ──
String get propertyPath => '/api/partner/properties/${_enc(api.session.hotelId)}';
Future<Map<String, dynamic>> getSettings() => getMap('$propertyPath/settings');
Future<void> saveSettings(Map<String, Object?> patch) => put('$propertyPath/settings', patch);
