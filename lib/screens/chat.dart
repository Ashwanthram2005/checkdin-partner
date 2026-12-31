import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

// ── data ──

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
String _text(Map<String, dynamic> r, List<String> keys) {
  for (final k in keys) {
    if (r[k] != null && '${r[k]}'.isNotEmpty) return '${r[k]}';
  }
  return '';
}

bool _isGuest(Object? sender) => '$sender' == 'guest';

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
        last: _text(r, ['last_body']),
        lastFromGuest: _isGuest(r['last_sender']),
        at: _date(r['last_at']),
        unread: int.tryParse('${r['unread'] ?? r['unread_count'] ?? 0}') ?? 0,
      );
}

/// The server lists every booking; [Conversation.last] is empty while nobody has written yet.
Future<List<Conversation>> getConversations() async => [
      for (final r in await getList('/api/partner/messages'))
        if ('${r['last_body'] ?? ''}'.isNotEmpty) Conversation.fromJson(r)
    ];

String _threadPath(String id) => '/api/partner/messages/${Uri.encodeComponent(id)}';

/// The messages, and whether the server still lets the hotel write.
Future<({List<ChatMessage> messages, bool open, String reason})> getThread(String bookingId) async {
  final data = await api.request(_threadPath(bookingId));
  final chat = asMap(data is Map ? data['chat'] : null);
  return (
    messages: [for (final r in asList(data)) ChatMessage.fromJson(r)]..sort((a, b) => a.at.compareTo(b.at)),
    open: chat['open'] != false,
    reason: '${chat['reason'] ?? ''}',
  );
}

Future<void> sendMessage(String bookingId, String body) => post(_threadPath(bookingId), {'body': body});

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
        .where((b) => (b.status == Status.checkedIn || b.status == Status.upcoming) && !b.external && !talking.contains(b.id))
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
            if (_chats == null && _error == null)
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
                  trailing: c.unread > 0 ? CountBadge(c.unread) : null,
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
  String _reason = '';
  bool _open = true, _sending = false, _busy = false;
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
          _messages = m.messages;
          _open = m.open;
          _reason = m.reason;
          _error = null;
        });
      }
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
            child: _messages == null && _error == null
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        reverse: true,
                        padding: const EdgeInsets.symmetric(horizontal: Sp.xl, vertical: Sp.md),
                        children: [
                          if (_error != null) note(_error!),
                          for (final m in msgs.reversed) ChatBubble(body: m.body, time: timeText(m.at), mine: !m.fromGuest),
                          if (msgs.isEmpty) empty('No messages yet. Say hello to ${widget.guest.split(' ').first}.', Icons.chat_rounded),
                        ],
                      ),
          ),
          if (_open)
            _composer()
          else
            BottomBar(
              child: Text(_reason == 'cancelled' ? 'This chat is closed because the booking was cancelled.' : 'This chat closed 24 hours after check-out.',
                  textAlign: TextAlign.center, style: TextStyle(color: C.muted)),
            ),
        ]),
      ),
    );
  }

  Widget _composer() => ChatInput(
        controller: _input,
        sending: _sending,
        onSend: _send,
        above: SingleChildScrollView(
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
      );
}
