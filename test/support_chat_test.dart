import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:partner/api.dart';
import 'package:partner/models.dart';
import 'package:partner/sample.dart';
import 'package:partner/screens/booking_detail.dart';
import 'package:partner/screens/more.dart';
import 'package:partner/screens/support.dart';
import 'package:partner/screens/support_chat.dart';
import 'package:partner/widgets.dart';

Map<String, Object?> _m(String role, String body, {String author = 'Asha', bool read = false, String? ts = '2026-12-31T04:00:00Z', String at = ''}) =>
    {'id': body, 'author': author, 'role': role, 'body': body, 'at': at, 'ts': ts, 'read': read};

/// Follows the support chat rules given for the Checkdin server.
class _Server extends PartnerApi {
  final chats = <Map<String, Object?>>[];
  final keys = <String?>[]; // the key of every POST
  final bodies = <Map<dynamic, dynamic>>[];
  final _saved = <String, Object>{};
  int reads = 0;

  /// The next POST is done, but its answer never arrives.
  bool loseNextAnswer = false;

  /// Nothing can be read.
  bool down = false;
  ApiError? refuseNext;

  @override
  Session get session => const Session(token: '', name: '', hotelId: 'H', roleId: 'prole1', userId: 'u');

  List<Map<String, Object?>> _messages(Map<String, Object?> c) => c['messages'] as List<Map<String, Object?>>;
  Map<String, Object?> _view(Map<String, Object?> c) => {
        ...c,
        'unread': _messages(c).where((m) => m['role'] == 'Agent' && m['read'] != true).length,
        'messages': [for (final m in _messages(c)) {...m}],
      };

  void add(String id, String category, List<Map<String, Object?>> messages, {String status = 'In Progress'}) => chats.add({
        'id': id, 'reference': 'SUP-$id', 'category': category, 'status': status, 'priority': 'Normal', 'messages': messages, //
      });

  @override
  Future<dynamic> request(String path, {String method = 'GET', Object? body, bool auth = true, String? idempotencyKey}) async {
    final parts = path.split('/');
    if (method == 'GET' && down) throw const ApiError('Could not reach the server. Check your internet connection.');
    if (method == 'GET' && parts.length == 4) return {'data': [for (final c in chats) _view(c)]};
    if (method == 'GET') {
      reads++;
      final c = chats.firstWhere((c) => c['id'] == parts[4]);
      for (final m in _messages(c).where((m) => m['role'] == 'Agent')) {
        m['read'] = true;
      }
      return _view(c);
    }
    keys.add(idempotencyKey);
    bodies.add(body! as Map);
    final refuse = refuseNext;
    refuseNext = null;
    if (refuse != null) throw refuse;
    final answer = _saved[idempotencyKey ?? ''] ??= _write(parts, body as Map);
    if (loseNextAnswer) {
      loseNextAnswer = false;
      throw const ApiError('Could not reach the server. Check your internet connection.');
    }
    return answer;
  }

  Object _write(List<String> parts, Map<dynamic, dynamic> body) {
    if (parts.length == 4) {
      add('N${chats.length}', '${body['category']}', [_m('Requester', '${body['description']}')], status: 'Open');
      return {'id': chats.last['id'], 'reference': chats.last['reference']};
    }
    final c = chats.firstWhere((c) => c['id'] == parts[4]);
    _messages(c).add(_m('Requester', '${body['body']}'));
    if (c['status'] == 'Resolved') c['status'] = 'Open';
    return _view(c);
  }
}

T _use<T extends PartnerApi>(T s) {
  final previous = api;
  api = s;
  addTearDown(() => api = previous);
  return s;
}

Future<void> _show(WidgetTester t, Widget screen) async {
  await t.pumpWidget(MaterialApp(home: screen));
  await t.pumpAndSettle();
}

Future<void> _write(WidgetTester t, String text) async {
  await t.enterText(find.byType(TextField), text);
  await t.tap(find.byIcon(Icons.send_rounded));
  await t.pumpAndSettle();
}

String _typed(WidgetTester t) => t.widget<TextField>(find.byType(TextField)).controller!.text;

void main() {
  test('the Idempotency-Key header is sent only when a key is given', () async {
    final seen = <String?>[];
    await http.runWithClient(() async {
      await HttpApi().request('/x', method: 'POST', body: const {}, idempotencyKey: 'key-12345');
      await HttpApi().request('/x', method: 'POST', body: const {});
    }, () => MockClient((r) async {
          seen.add(r.headers['Idempotency-Key']);
          return http.Response('{}', 200);
        }));
    expect(seen, ['key-12345', null]);
  });

  test('a key is kept only while nobody knows if the message arrived', () async {
    final s = _use(_Server()..add('1', 'Other', []));
    final retry = RetryKey();
    Future<void> send(String text, [ApiError? refuse]) async {
      s.refuseNext = refuse;
      try {
        await retry.send('/api/partner/support/1/messages', {'body': text});
      } on ApiError catch (_) {}
    }

    await send('a', const ApiError('Lost'));
    await send('a', const ApiError('Crashed', 500));
    await send('a', const ApiError('Already being processed.', 409, 'IN_PROGRESS'));
    await send('a', const ApiError('Refused', 400, 'VALIDATION'));
    expect(s.keys.toSet().length, 1);
    expect(RegExp(r'^[A-Za-z0-9_-]{8,100}$').hasMatch(s.keys.first!), isTrue); // the server's own rule
    await send('a'); // refused before: a used key would only repeat the old answer
    await send('a'); // sent before: writing the same again is a new message
    expect(s.keys.toSet().length, 3);
  });

  testWidgets('starting a chat sends the right fields and opens it', (t) async {
    final s = _use(_Server());
    await _show(t, const SupportScreen());
    expect(find.text('No chats yet'), findsOneWidget);
    await t.tap(find.text('New chat'));
    await t.pumpAndSettle();
    await t.tap(find.text('Send'));
    await t.pumpAndSettle();
    expect(find.text('Write your message first.'), findsOneWidget);
    expect(s.keys, isEmpty);

    await t.enterText(find.byType(TextField).last, 'The payout is late');
    await t.tap(find.text('Send'));
    await t.pumpAndSettle();
    expect(s.bodies.single, {'chat': true, 'description': 'The payout is late', 'category': 'Booking Issue', 'priority': 'Normal'});
    expect(s.keys.single, isNotNull);
    expect(find.text('Checkdin support'), findsOneWidget);
    expect(find.text('The payout is late'), findsOneWidget);
  });

  testWidgets('a guest at the front desk is always urgent', (t) async {
    final s = _use(_Server());
    await _show(t, const SupportScreen());
    await t.tap(find.text('New chat'));
    await t.pumpAndSettle();
    await t.tap(find.text('Booking Issue'));
    await t.pumpAndSettle();
    await t.tap(find.text(guestAtDesk).last);
    await t.pumpAndSettle();
    await t.tap(find.text('Normal')); // locked
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'CHK123');
    await t.enterText(find.byType(TextField).last, 'Guest is waiting');
    await t.tap(find.text('Send'));
    await t.pumpAndSettle();
    expect(s.bodies.single['priority'], 'Urgent');
    expect(s.bodies.single['bookingReference'], 'CHK123');
    expect(ticketCategories, contains(guestAtDesk));
  });

  testWidgets("a refused new chat shows the server's words and keeps the message", (t) async {
    final s = _use(_Server()..refuseNext = const ApiError('That booking code was not found for your property.', 400, 'VALIDATION'));
    await _show(t, const NewSupportChatScreen());
    await t.enterText(find.byType(TextField).last, 'Please check this');
    await t.tap(find.text('Send'));
    await t.pumpAndSettle();
    expect(find.text('That booking code was not found for your property.'), findsOneWidget);
    expect(find.text('Please check this'), findsOneWidget);
    expect(s.chats, isEmpty);
  });

  testWidgets('a lost connection on a new chat does not make two chats', (t) async {
    final s = _use(_Server()..loseNextAnswer = true);
    await _show(t, const SupportScreen());
    await t.tap(find.text('New chat'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Hello');
    await t.tap(find.text('Send'));
    await t.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    await t.tap(find.text('Send'));
    await t.pumpAndSettle();
    expect(s.keys.length, 2);
    expect(s.keys.toSet().length, 1);
    expect(s.chats.length, 1);
  });

  testWidgets('replying shows the message with a Sent tick, then Read', (t) async {
    final s = _use(_Server()..add('1', 'Payout Issue', [_m('Agent', 'How can we help?', author: 'Priya')]));
    await _show(t, const SupportChatScreen('1'));
    expect(find.text('Priya'), findsOneWidget);
    await _write(t, 'My payout is late');
    expect(s.bodies.single, {'body': 'My payout is late'});
    expect(_typed(t), isEmpty);
    expect(find.text('My payout is late'), findsOneWidget);
    expect(find.byIcon(Icons.done_rounded), findsOneWidget);
    s._messages(s.chats.first).last['read'] = true;
    await t.pump(const Duration(seconds: 8));
    await t.pump();
    expect(find.byIcon(Icons.done_all_rounded), findsOneWidget);
  });

  testWidgets('retrying after a lost connection uses the same key and sends once', (t) async {
    final s = _use(_Server()..add('1', 'Other', [_m('Agent', 'Hi', author: 'Priya')]));
    await _show(t, const SupportChatScreen('1'));
    s.loseNextAnswer = s.down = true;
    await _write(t, 'Are you there?');
    expect(find.textContaining('Could not reach the server'), findsWidgets);
    expect(_typed(t), 'Are you there?');
    await t.tap(find.byIcon(Icons.send_rounded));
    await t.pumpAndSettle();
    expect(s.keys.length, 2);
    expect(s.keys.toSet().length, 1);
    expect(s._messages(s.chats.first).length, 2);
    expect(_typed(t), isEmpty);
    expect(find.textContaining('Could not reach the server'), findsNothing);

    s.loseNextAnswer = true;
    await _write(t, 'First words');
    await _write(t, 'Other words'); // a changed message is a new message
    expect(s.keys.toSet().length, 3);
  });

  testWidgets('a message that arrived without an answer is not left to be sent again', (t) async {
    final s = _use(_Server()..add('1', 'Other', [_m('Requester', 'Hello')]));
    await _show(t, const SupportChatScreen('1'));
    s.loseNextAnswer = true;
    await _write(t, 'Hello'); // the same words as an earlier message
    expect(_typed(t), isEmpty);
    expect(find.textContaining('Could not reach the server'), findsNothing);
    expect(find.text('Hello'), findsNWidgets(2));
    await _write(t, 'Hello'); // written once more on purpose
    expect(s.keys.toSet().length, 2);
    expect(s._messages(s.chats.first).length, 3);
  });

  testWidgets('a message that never arrived stays in the box', (t) async {
    final s = _use(_Server()..add('1', 'Other', [_m('Requester', 'Hello')]));
    await _show(t, const SupportChatScreen('1'));
    s.refuseNext = const ApiError('Could not reach the server. Check your internet connection.');
    await _write(t, 'Hello');
    expect(_typed(t), 'Hello');
    expect(find.textContaining('Could not reach the server'), findsOneWidget);
  });

  testWidgets('unsent text is still there after going back', (t) async {
    _use(_Server()..add('draft', 'Other', [_m('Requester', 'Hello')]));
    await _show(t, const SupportChatScreen('draft'));
    await t.enterText(find.byType(TextField), 'Half a mess');
    await t.pumpWidget(const SizedBox());
    await _show(t, const SupportChatScreen('draft'));
    expect(_typed(t), 'Half a mess');
    await _write(t, 'Half a message');
    await t.pumpWidget(const SizedBox());
    await _show(t, const SupportChatScreen('draft'));
    expect(_typed(t), isEmpty);
  });

  testWidgets('on Windows Enter sends and Shift+Enter does not', (t) async {
    final s = _use(_Server()..add('1', 'Other', [_m('Requester', 'Hello')]));
    await _show(t, const SupportChatScreen('1'));
    await t.enterText(find.byType(TextField), 'From the desk');
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await t.pumpAndSettle();
    expect(s.bodies, isEmpty);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(s.bodies.single, {'body': 'From the desk'});
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('help from a booking fills in the booking ID', (t) async {
    final s = _use(_Server());
    final b = Booking.fromJson(const {'id': 'B1', 'reference': 'CHK777', 'guest_name': 'Asha', 'status': 'completed', 'duration': 3});
    await _show(t, BookingDetailScreen(b));
    await t.scrollUntilVisible(find.text('Get help with this booking'), 200, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Get help with this booking'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Wrong amount');
    await t.tap(find.text('Send'));
    await t.pumpAndSettle();
    expect(s.bodies.single['bookingReference'], 'CHK777');
    expect(find.text('Wrong amount'), findsOneWidget);
  });

  test('chats with unread replies come first, then the newest', () async {
    _use(_Server()
      ..add('old', 'Other', [_m('Requester', 'a', ts: '2026-12-01T04:00:00Z')])
      ..add('new', 'Other', [_m('Requester', 'b', ts: '2026-12-30T04:00:00Z')])
      ..add('unread', 'Other', [_m('Agent', 'c', ts: '2026-11-01T04:00:00Z')]));
    expect([for (final c in await getSupportChats()) c.id], ['unread', 'new', 'old']);
    expect(supportUnread.value, 1);
  });

  test('days have names', () {
    final now = DateTime(2027, 1, 1, 9);
    expect(dayLabel(DateTime(2027, 1, 1), now), 'Today');
    expect(dayLabel(DateTime(2026, 12, 31, 23), now), 'Yesterday');
    expect(dayLabel(DateTime(2026, 12, 30), now), 'Wed, 30 Dec');
  });

  testWidgets('the menu shows how many replies are waiting', (t) async {
    _use(SampleApi());
    supportUnread.value = 0;
    await getSupportChats();
    await _show(t, const Scaffold(body: MoreScreen()));
    await t.scrollUntilVisible(find.text('Support & FAQs'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('New reply from Checkdin'), findsOneWidget);
    expect(t.widget<CountBadge>(find.byType(CountBadge)).n, 1);
  });

  testWidgets('unread replies are counted, and cleared once the chat was opened', (t) async {
    _use(_Server()
      ..add('1', 'Payout Issue', [_m('Requester', 'Hello'), _m('Agent', 'One', author: 'Priya'), _m('Agent', 'Two', author: 'Priya')])
      ..add('2', 'Technical Issue', [_m('Requester', 'It works now')], status: 'Resolved'));
    await _show(t, const SupportScreen());
    expect(t.widget<CountBadge>(find.byType(CountBadge)).n, 2);
    expect(find.text('Priya: Two'), findsOneWidget);
    expect(find.text('You: It works now'), findsOneWidget);
    expect(find.text('Resolved'), findsOneWidget);
    expect(supportUnread.value, 2);
    await t.tap(find.text('Payout Issue'));
    await t.pumpAndSettle();
    expect(supportUnread.value, 0); // the badge goes while the chat is still open
    await t.tap(find.byIcon(Icons.arrow_back_rounded));
    await t.pumpAndSettle();
    expect(find.text('Priya: Two'), findsOneWidget);
    expect(find.byType(CountBadge), findsNothing);
  });

  testWidgets('new messages are read every 8 seconds, not in the background and not after closing', (t) async {
    addTearDown(() => t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    final s = _use(_Server()..add('1', 'Other', [_m('Requester', 'Hello')]));
    await _show(t, const SupportChatScreen('1'));
    expect(s.reads, 1);
    s._messages(s.chats.first).add(_m('Agent', 'Hi Asha', author: 'Priya'));
    await t.pump(const Duration(seconds: 8));
    await t.pump();
    expect(s.reads, 2);
    expect(find.text('Hi Asha'), findsOneWidget);

    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await t.pump(const Duration(minutes: 1));
    expect(s.reads, 2);
    for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    await t.pump();
    expect(s.reads, 3); // at once on coming back

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 1));
    expect(s.reads, 3);
  });

  testWidgets('a resolved chat can be written to again', (t) async {
    final s = _use(_Server()..add('1', 'Other', [_m('Requester', 'Hello', ts: null, at: '2 Dec 2026, 14:05')], status: 'Resolved'));
    await _show(t, const SupportChatScreen('1'));
    expect(find.textContaining('Write again to reopen it.'), findsOneWidget);
    expect(find.text('2 Dec 2026, 14:05'), findsOneWidget); // an old message has only this
    await _write(t, 'Still broken');
    expect(s.chats.first['status'], 'Open');
    expect(find.textContaining('Write again to reopen it.'), findsNothing);
  });

  testWidgets('support has email and FAQs, but no phone number', (t) async {
    _use(SampleApi());
    await _show(t, const SupportScreen());
    expect(find.text(supportEmail), findsOneWidget);
    expect(find.text('FAQs'), findsOneWidget);
    expect(find.textContaining('+91'), findsNothing);
    expect(find.byType(CountBadge), findsOneWidget);
    await t.tap(find.text('Payout Issue'));
    await t.pumpAndSettle();
    expect(find.text('Sample agent'), findsOneWidget);
    await _write(t, 'Thank you');
    expect(find.text('Thank you'), findsOneWidget);
  });
}
