import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'messages.dart';

// ── data ──

/// Thrown when the server has no chat endpoints, so the app can offer WhatsApp instead.
class ChatUnavailable implements Exception {}

bool _missing(Object e) => e is ApiError && (e.status == 404 || e.status == 501);
DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
String _text(Map<String, dynamic> r, List<String> keys) {
  for (final k in keys) {
    if (r[k] != null && '${r[k]}'.isNotEmpty) return '${r[k]}';
  }
  return '';
}

bool _isGuest(Object? sender) => const ['guest', 'customer', 'user'].contains('${sender ?? ''}'.toLowerCase());

class ChatMessage {
  final String id, body;
  final bool fromGuest;
  final DateTime at;
  const ChatMessage({required this.id, required this.body, required this.fromGuest, required this.at});
  factory ChatMessage.fromJson(Map<String, dynamic> r) => ChatMessage(
        id: _text(r, ['id', '_id']),
        body: _text(r, ['body', 'message', 'text']),
        fromGuest: _isGuest(r['sender'] ?? r['from'] ?? r['sender_type'] ?? r['role']),
        at: _date(r['created_at'] ?? r['sent_at'] ?? r['at']) ?? DateTime.now(),
      );
}

class Conversation {
  final String bookingId, guest, last;
  final bool lastFromGuest;
  final DateTime? at;
  final int unread;
  const Conversation({required this.bookingId, required this.guest, required this.last, required this.lastFromGuest, this.at, this.unread = 0});
  factory Conversation.fromJson(Map<String, dynamic> r) => Conversation(
        bookingId: _text(r, ['booking_id', 'bookingId', 'id']),
        guest: _text(r, ['guest_name', 'customer_name', 'guest', 'name']),
        last: _text(r, ['last_message', 'body', 'message']),
        lastFromGuest: _isGuest(r['last_sender'] ?? r['sender']),
        at: _date(r['last_at'] ?? r['updated_at'] ?? r['created_at']),
        unread: int.tryParse('${r['unread'] ?? r['unread_count'] ?? 0}') ?? 0,
      );
}

Future<List<Conversation>> getConversations() async {
  try {
    return [for (final r in await getList('/api/partner/messages')) Conversation.fromJson(r)];
  } catch (e) {
    if (_missing(e)) throw ChatUnavailable();
    rethrow;
  }
}

// The portal uses /messages/:bookingId; an older server draft used /bookings/:id/messages.
List<String> _threadPaths(String id) {
  final e = Uri.encodeComponent(id);
  return ['/api/partner/messages/$e', '/api/partner/bookings/$e/messages'];
}

int _route = 0;

Future<List<ChatMessage>> getThread(String bookingId) async {
  final paths = _threadPaths(bookingId);
  for (var i = 0; i < paths.length; i++) {
    final at = (_route + i) % paths.length;
    try {
      final rows = await getList(paths[at]);
      _route = at;
      return [for (final r in rows) ChatMessage.fromJson(r)]..sort((a, b) => a.at.compareTo(b.at));
    } catch (e) {
      if (!_missing(e)) rethrow;
    }
  }
  throw ChatUnavailable();
}

const maxMessage = 1000;

Future<void> sendMessage(String bookingId, String body) async {
  try {
    await post(_threadPaths(bookingId)[_route], {'body': body, 'message': body});
  } catch (e) {
    if (_missing(e)) throw ChatUnavailable();
    rethrow;
  }
}

/// The three ready messages from the partner portal.
Map<String, String> quickReplies(String guest, DateTime? checkOut) {
  final first = guest.trim().split(' ').first;
  final name = first.isEmpty ? '' : ' $first';
  return {
    'Room ready': 'Hi$name, your room is ready. See you soon!',
    'Carry ID': 'Hi$name, please carry a valid government photo ID for check-in.',
    'Check-out soon': checkOut == null
        ? 'Hi$name, a reminder that your check-out time is coming up soon.'
        : 'Hi$name, a reminder that your check-out is at ${timeText(checkOut)}.',
  };
}

// ── list of conversations ──

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});
  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  List<Conversation>? _chats;
  List<Booking> _bookings = const [];
  bool _off = false;
  String? _error;
  String _search = '';
  Timer? _timer;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    try {
      final chats = await getConversations();
      final bookings = await getBookings().catchError((Object _) => _bookings);
      if (!mounted) return;
      setState(() {
        _chats = chats..sort((a, b) => (b.at ?? DateTime(2000)).compareTo(a.at ?? DateTime(2000)));
        _bookings = bookings;
        _error = null;
      });
    } on ChatUnavailable {
      if (mounted) setState(() => _off = true);
      _timer?.cancel();
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiError ? e.message : 'Could not load chats.');
    } finally {
      _busy = false;
    }
  }

  Booking? _booking(String id) {
    for (final b in _bookings) {
      if (b.id == id || b.reference == id) return b;
    }
    return null;
  }

  Future<void> _open(String id, String guest, Booking? b) async {
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => ChatScreen(bookingId: id, guest: guest, phone: b?.phone ?? '', checkOut: b?.checkOut)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.toLowerCase();
    final chats = (_chats ?? const <Conversation>[]).where((c) {
      final name = c.guest.isNotEmpty ? c.guest : (_booking(c.bookingId)?.guest ?? '');
      return q.isEmpty || name.toLowerCase().contains(q) || c.bookingId.toLowerCase().contains(q);
    }).toList();
    final talking = {for (final c in _chats ?? const <Conversation>[]) c.bookingId};
    final others = _bookings
        .where((b) => (b.status == Status.checkedIn || b.status == Status.upcoming) && !talking.contains(b.id))
        .where((b) => q.isEmpty || b.guest.toLowerCase().contains(q))
        .toList();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.all(Sp.xl), children: [
            const TitleBar(title: 'Guest chat'),
            gap(Sp.lg),
            if (_off) ...[
              note("In-app chat isn't switched on on the server yet. You can still message guests on WhatsApp."),
              PillBtn('Message on WhatsApp', kind: BtnKind.dark, expand: true, onTap: () => open(context, const MessagesScreen())),
            ] else if (_chats == null && _error == null)
              const Padding(padding: EdgeInsets.all(Sp.x4), child: Center(child: CircularProgressIndicator()))
            else ...[
              if (_error != null) note(_error!),
              TextField(
                onChanged: (v) => setState(() => _search = v),
                decoration: boxed('Search guest or booking').copyWith(prefixIcon: const Icon(Icons.search_rounded)),
              ),
              gap(),
              if (chats.isEmpty && others.isEmpty) empty('No chats yet', Icons.chat_rounded),
              for (final c in chats)
                tile(
                  Icons.chat_rounded,
                  c.guest.isNotEmpty ? c.guest : (_booking(c.bookingId)?.guest ?? 'Booking ${c.bookingId}'),
                  sub: '${c.lastFromGuest ? '' : 'You: '}${c.last}',
                  trailing: c.unread > 0 ? _Badge(c.unread) : null,
                  onTap: () {
                    final b = _booking(c.bookingId);
                    _open(c.bookingId, c.guest.isNotEmpty ? c.guest : (b?.guest ?? 'Guest'), b);
                  },
                ),
              if (others.isNotEmpty) ...[
                const SectionLabel('Start a chat'),
                for (final b in others)
                  tile(Icons.person_outline_rounded, b.guest,
                      sub: '${b.status.label} · ${dayText(b.checkIn)} ${timeText(b.checkIn)}', onTap: () => _open(b.id, b.guest, b)),
              ],
            ],
          ]),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final int n;
  const _Badge(this.n);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: Sp.xxs),
        decoration: BoxDecoration(color: C.inkBg, borderRadius: BorderRadius.circular(R.pill)),
        child: Text(n > 99 ? '99+' : '$n', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w800, color: C.lime)),
      );
}

// ── one chat ──

class ChatScreen extends StatefulWidget {
  final String bookingId, guest, phone;
  final DateTime? checkOut;
  const ChatScreen({super.key, required this.bookingId, required this.guest, this.phone = '', this.checkOut});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  List<ChatMessage>? _messages;
  bool _off = false, _sending = false, _busy = false;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 6), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    try {
      final m = await getThread(widget.bookingId);
      if (mounted) {
        setState(() {
          _messages = m;
          _error = null;
        });
      }
    } on ChatUnavailable {
      _timer?.cancel();
      if (mounted) setState(() => _off = true);
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiError ? e.message : 'Could not load messages.');
    } finally {
      _busy = false;
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final ok = await attempt(context, () => sendMessage(widget.bookingId, text));
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) {
      _input.clear();
      _busy = false;
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final msgs = _messages ?? const <ChatMessage>[];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xl, Sp.xl, Sp.sm),
            child: TitleBar(
              title: widget.guest,
              trailing: widget.phone.isEmpty
                  ? null
                  : CircleBtn(icon: Icons.call_rounded, tooltip: 'Call guest', onTap: () => launchUrl(Uri(scheme: 'tel', path: widget.phone))),
            ),
          ),
          Expanded(
            child: _off
                ? ListView(padding: const EdgeInsets.all(Sp.xl), children: [
                    note("In-app chat isn't switched on on the server yet. You can still message guests on WhatsApp."),
                    PillBtn('Message on WhatsApp', kind: BtnKind.dark, expand: true, onTap: () => open(context, const MessagesScreen())),
                  ])
                : _messages == null && _error == null
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        reverse: true,
                        padding: const EdgeInsets.symmetric(horizontal: Sp.xl, vertical: Sp.md),
                        children: [
                          if (_error != null) note(_error!),
                          for (final m in msgs.reversed) _Bubble(m),
                          if (msgs.isEmpty) empty('No messages yet. Say hello to ${widget.guest.split(' ').first}.', Icons.chat_rounded),
                        ],
                      ),
          ),
          if (!_off) _composer(),
        ]),
      ),
    );
  }

  Widget _composer() => Container(
        padding: EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.lg, Sp.md + MediaQuery.of(context).padding.bottom),
        decoration: BoxDecoration(
          color: C.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(R.xl)),
          boxShadow: kSheetShadow,
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final q in quickReplies(widget.guest, widget.checkOut).entries)
                Padding(
                  padding: const EdgeInsets.only(right: Sp.sm),
                  child: ActionChip(
                    label: Text(q.key),
                    onPressed: () => setState(() {
                      _input.text = q.value;
                      _input.selection = TextSelection.collapsed(offset: q.value.length);
                    }),
                  ),
                ),
            ]),
          ),
          gap(Sp.sm),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 4,
                maxLength: maxMessage,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Write a message',
                  counterText: '',
                  filled: true,
                  fillColor: C.bg,
                  contentPadding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: Sp.md),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(R.xl), borderSide: BorderSide.none),
                ),
              ),
            ),
            const SizedBox(width: Sp.sm),
            _sending
                ? const Padding(padding: EdgeInsets.all(Sp.md), child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
                : CircleBtn(icon: Icons.send_rounded, tooltip: 'Send', onTap: _send),
          ]),
        ]),
      );
}

class _Bubble extends StatelessWidget {
  final ChatMessage m;
  const _Bubble(this.m);
  @override
  Widget build(BuildContext context) {
    final mine = !m.fromGuest;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: Sp.sm),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .75),
        padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm),
        decoration: BoxDecoration(
          color: mine ? C.inkBg : C.card,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(R.lg),
            topRight: const Radius.circular(R.lg),
            bottomLeft: Radius.circular(mine ? R.lg : R.xs),
            bottomRight: Radius.circular(mine ? R.xs : R.lg),
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(m.body, style: TextStyle(fontSize: Fs.md, color: mine ? P.grey94 : C.ink)),
          Text(timeText(m.at), style: TextStyle(fontSize: Fs.xs, color: mine ? P.whiteA60 : C.muted)),
        ]),
      ),
    );
  }
}
