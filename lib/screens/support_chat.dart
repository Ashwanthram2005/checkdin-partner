import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets.dart';
import 'support.dart';

// Chat between the hotel and Checkdin. Guest chat is separate, in chat.dart.

// ── data ──

class SupportMessage {
  final String author, body;

  /// Written by the hotel, not by Checkdin.
  final bool mine;
  final bool read;

  /// The time as text. Old messages have only this, without [ts].
  final String at;
  final DateTime? ts;
  const SupportMessage({required this.author, required this.body, required this.mine, required this.read, required this.at, this.ts});
  factory SupportMessage.fromJson(Map<String, dynamic> r) => SupportMessage(
        author: '${r['author'] ?? ''}',
        body: '${r['body'] ?? ''}',
        mine: r['role'] != 'Agent',
        read: r['read'] == true,
        at: '${r['at'] ?? ''}',
        ts: DateTime.tryParse('${r['ts'] ?? ''}')?.toLocal(),
      );

  String get name => mine
      ? 'You'
      : author.isEmpty
          ? 'Checkdin'
          : author;

  String timeLabel([DateTime? now]) {
    final t = ts, n = now ?? DateTime.now();
    if (t == null) return at;
    final today = t.year == n.year && t.month == n.month && t.day == n.day;
    return today ? timeText(t) : '${dateLabel(t)}, ${timeText(t)}';
  }
}

class SupportChat {
  final String id, reference, category, status, priority, bookingReference;
  final int unread;
  final List<SupportMessage> messages;
  const SupportChat({
    required this.id,
    required this.reference,
    required this.category,
    required this.status,
    this.priority = '',
    this.bookingReference = '',
    this.unread = 0,
    this.messages = const [],
  });
  factory SupportChat.fromJson(Map<String, dynamic> r) => SupportChat(
        id: '${r['id'] ?? ''}',
        reference: '${r['reference'] ?? ''}',
        category: '${r['category'] ?? 'Support'}',
        status: '${r['status'] ?? 'Open'}',
        priority: '${r['priority'] ?? ''}',
        bookingReference: '${r['bookingReference'] ?? ''}',
        unread: int.tryParse('${r['unread'] ?? 0}') ?? 0,
        messages: [for (final m in asList(r['messages'] ?? const <Object>[])) SupportMessage.fromJson(m)],
      );

  bool get resolved => status == 'Resolved';

  /// "You: hello" for the list.
  String get preview => messages.isEmpty ? '' : '${messages.last.name}: ${messages.last.body.replaceAll(RegExp(r'\s+'), ' ')}';
}

const _path = '/api/partner/support';
String _chatPath(String id) => '$_path/${Uri.encodeComponent(id)}';

Future<List<SupportChat>> getSupportChats() async => [for (final r in await getList(_path)) SupportChat.fromJson(r)];

/// Also marks Checkdin's replies as read on the server.
Future<SupportChat> getSupportChat(String id) async => SupportChat.fromJson(await getMap(_chatPath(id)));

/// A guest waiting at the desk cannot wait for a normal answer.
const guestAtDesk = 'Guest at the front desk';

/// Runs [job] every [every] while the app can be seen. Stops in the background and runs at once on coming back.
/// On Windows it goes on while the window is visible, also when another window is in use.
class Poller with WidgetsBindingObserver {
  final Duration every;
  final VoidCallback job;
  Timer? _timer;

  Poller(this.every, this.job) {
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  void _start() => _timer ??= Timer.periodic(every, (_) => job());

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && state != AppLifecycleState.inactive) return _stop();
    if (_timer != null) return;
    _start();
    job();
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
  }
}

class ChatStatusTag extends StatelessWidget {
  final String status;
  const ChatStatusTag(this.status, {super.key});
  @override
  Widget build(BuildContext context) => status == 'Resolved' ? Tag(status, bg: C.bg, fg: C.muted) : Tag(status);
}

String _errorText(Object e) => e is ApiError ? e.message : 'Something went wrong. Please try again.';

// ── new chat ──

/// Closes with the id of the new chat.
class NewSupportChatScreen extends StatefulWidget {
  const NewSupportChatScreen({super.key});
  @override
  State<NewSupportChatScreen> createState() => _NewSupportChatScreenState();
}

class _NewSupportChatScreenState extends State<NewSupportChatScreen> {
  final _booking = TextEditingController(), _message = TextEditingController();
  final _retry = RetryKey();
  String _category = ticketCategories.first;
  bool _urgent = false, _busy = false;
  String? _error;

  bool get _atDesk => _category == guestAtDesk;

  @override
  void dispose() {
    _booking.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    final message = _message.text.trim(), booking = _booking.text.trim();
    if (message.isEmpty) return setState(() => _error = 'Write your message first.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final answer = await _retry.send(_path, {
        'chat': true,
        'description': message,
        'category': _category,
        'priority': _atDesk || _urgent ? 'Urgent' : 'Normal',
        if (booking.isNotEmpty) 'bookingReference': booking,
      });
      if (mounted) Navigator.pop(context, '${answer['id']}');
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(Sp.xl), children: [
            const TitleBar(title: 'New chat'),
            gap(Sp.lg),
            DropdownButtonFormField<String>(
              initialValue: _category,
              isExpanded: true,
              decoration: boxed('Category'),
              items: [for (final c in ticketCategories) DropdownMenuItem(value: c, child: Text(c))],
              onChanged: _busy ? null : (v) => setState(() => _category = v ?? _category),
            ),
            gap(),
            SegmentPill(
              options: const ['Normal', 'Urgent'],
              selected: _atDesk || _urgent ? 1 : 0,
              onChanged: (i) {
                if (!_atDesk && !_busy) setState(() => _urgent = i == 1);
              },
            ),
            if (_atDesk) ...[gap(Sp.sm), note('A guest at the front desk is always urgent.')],
            gap(),
            TextField(controller: _booking, enabled: !_busy, maxLength: 64, decoration: boxed('Booking ID (optional)').copyWith(counterText: '')),
            gap(),
            TextField(
              controller: _message,
              enabled: !_busy,
              minLines: 4,
              maxLines: 8,
              maxLength: maxMessage,
              textCapitalization: TextCapitalization.sentences,
              decoration: boxed('Message'),
            ),
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: Sp.md), child: Text(_error!, style: TextStyle(color: C.red))),
            PillBtn('Send', kind: BtnKind.dark, expand: true, loading: _busy, onTap: _send),
          ]),
        ),
      );
}

// ── one chat ──

class SupportChatScreen extends StatefulWidget {
  final String id;
  const SupportChatScreen(this.id, {super.key});
  @override
  State<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends State<SupportChatScreen> {
  final _input = TextEditingController();
  final _retry = RetryKey();
  late final Poller _poller;
  SupportChat? _chat;
  bool _loading = false, _sending = false;
  int _sent = 0;
  String? _error, _sendError;

  @override
  void initState() {
    super.initState();
    _load();
    _poller = Poller(const Duration(seconds: 8), _load);
  }

  @override
  void dispose() {
    _poller.dispose();
    _input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading || !mounted) return;
    _loading = true;
    final sent = _sent;
    try {
      final chat = await getSupportChat(widget.id);
      // An answer asked for before the last message was sent does not have that message yet.
      if (mounted && sent == _sent) {
        setState(() {
          _chat = chat;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = _errorText(e));
    } finally {
      _loading = false;
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _sendError = null;
    });
    try {
      final chat = SupportChat.fromJson(await _retry.send('${_chatPath(widget.id)}/messages', {'body': text}));
      if (!mounted) return;
      _sent++;
      if (_input.text.trim() == text) _input.clear();
      // A repeated answer to a retry can be older than what is on the screen.
      final older = chat.messages.length < (_chat?.messages.length ?? 0);
      setState(() {
        _sending = false;
        _error = null;
        if (!older) _chat = chat;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _sendError = _errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = _chat;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          const Padding(padding: EdgeInsets.fromLTRB(Sp.xl, Sp.xl, Sp.xl, Sp.sm), child: TitleBar(title: 'Checkdin support')),
          if (chat != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Sp.xl),
              child: Row(children: [
                Expanded(
                  child: Text(
                    [
                      chat.category,
                      if (chat.priority == 'Urgent') 'Urgent',
                      '#${chat.reference}',
                      if (chat.bookingReference.isNotEmpty) 'Booking ${chat.bookingReference}',
                    ].join(' · '),
                    style: TextStyle(fontSize: Fs.sm, color: C.muted),
                  ),
                ),
                const SizedBox(width: Sp.sm),
                ChatStatusTag(chat.status),
              ]),
            ),
          Expanded(
            child: chat == null && _error == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(horizontal: Sp.xl, vertical: Sp.md),
                    children: [
                      if (_error != null) note(_error!),
                      for (final m in (chat?.messages ?? const <SupportMessage>[]).reversed)
                        ChatBubble(body: m.body, time: m.timeLabel(), mine: m.mine, name: m.mine ? '' : m.name, read: m.mine ? m.read : null),
                    ],
                  ),
          ),
          if (chat != null)
            ChatInput(
              controller: _input,
              sending: _sending,
              onSend: _send,
              error: _sendError,
              above: chat.resolved
                  ? Text('This chat is resolved. Write again to reopen it.', style: TextStyle(fontSize: Fs.sm, color: C.muted))
                  : null,
            ),
        ]),
      ),
    );
  }
}
