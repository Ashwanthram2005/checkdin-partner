import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

const _slots = {
  '3 hours': ('price_3h', 'active_3h'),
  '6 hours': ('price_6h', 'active_6h'),
  '9 hours': ('price_9h', 'active_9h'),
  'Day Use': ('price_12h', 'active_12h'),
  'Full day': ('price_fullday', 'active_fullday'),
};

class PricingScreen extends StatelessWidget {
  const PricingScreen({super.key});

  @override
  Widget build(BuildContext context) => Loader<(Map<String, dynamic>, List<Map<String, dynamic>>)>(
        title: 'Pricing',
        load: () async => (await getMap('/api/partner/pricing'), await getList('/api/partner/room-types')),
        builder: (context, d, reload) => [_PricingForm(d.$1, d.$2, reload, key: ObjectKey(d.$1))],
      );
}

class _PricingForm extends StatefulWidget {
  final Map<String, dynamic> pricing;

  /// When a hotel has room types, each one has its own full-day price.
  final List<Map<String, dynamic>> rooms;
  final Future<void> Function() reload;
  const _PricingForm(this.pricing, this.rooms, this.reload, {super.key});
  @override
  State<_PricingForm> createState() => _PricingFormState();
}

int _whole(Object? v) => (num.tryParse('${v ?? 0}') ?? 0).round();

class _PricingFormState extends State<_PricingForm> {
  bool get _perRoom => widget.rooms.isNotEmpty;
  late final Map<String, TextEditingController> _text = {
    for (final k in [..._slots.values.map((s) => s.$1), 'extra_hour'])
      if (k != 'price_fullday' || !_perRoom) k: TextEditingController(text: '${_whole(widget.pricing[k])}'),
  };
  late final Map<String, bool> _on = {for (final s in _slots.values) s.$2: widget.pricing[s.$2] != false};
  late final List<TextEditingController> _roomPrice = [
    for (final r in widget.rooms) TextEditingController(text: '${_whole(r['pricePerNight'])}'),
  ];
  late final List<bool> _roomOn = [for (final r in widget.rooms) r['active'] == true];
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [..._text.values, ..._roomPrice]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    for (final e in _slots.entries) {
      if (_text.containsKey(e.value.$1) && _on[e.value.$2]! && _whole(_text[e.value.$1]!.text) <= 0) {
        return toast(context, 'Set a price for ${e.key}, or turn it off');
      }
    }
    setState(() => _saving = true);
    await attempt(context, () async {
      // Room prices first: turning Full day on needs one.
      for (var i = 0; i < widget.rooms.length; i++) {
        final r = widget.rooms[i], price = _whole(_roomPrice[i].text);
        final change = {
          if (price != _whole(r['pricePerNight'])) 'pricePerNight': price,
          if (_roomOn[i] != (r['active'] == true)) 'active': _roomOn[i],
        };
        if (change.isNotEmpty) await put('/api/partner/room-types/${Uri.encodeComponent('${r['id']}')}', change);
      }
      await put('/api/partner/pricing', {for (final e in _text.entries) e.key: _whole(e.value.text), ..._on});
    }, done: 'Prices saved');
    if (!mounted) return;
    setState(() => _saving = false);
    await widget.reload();
  }

  Widget _field(TextEditingController c, String label) => TextField(
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
        enabled: api.can('pricing'),
        decoration: boxed(label),
      );

  Widget _row(Widget field, bool on, ValueChanged<bool> change) => Padding(
        padding: const EdgeInsets.only(bottom: Sp.md),
        child: Row(children: [
          Expanded(child: field),
          const SizedBox(width: Sp.md),
          BrandSwitch(value: on, onChanged: (v) {
            if (api.can('pricing')) setState(() => change(v));
          }),
        ]),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        note('Your prices include GST. Day Use has two fixed slots, 9 AM to 9 PM and 9 PM to 9 AM, and one price covers both.'),
        for (final e in _slots.entries)
          _row(
            _text[e.value.$1] == null
                ? const Text('Full day (prices per room type below)', style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700))
                : _field(_text[e.value.$1]!, '${e.key} (₹)'),
            _on[e.value.$2]!,
            (v) => _on[e.value.$2] = v,
          ),
        if (_perRoom) const SectionLabel('Full day price per night'),
        for (var i = 0; i < widget.rooms.length; i++)
          _row(_field(_roomPrice[i], '${widget.rooms[i]['name'] ?? 'Room'} (₹)'), _roomOn[i], (v) => _roomOn[i] = v),
        const SectionLabel('Stay extension'),
        _field(_text['extra_hour']!, 'Each extra hour (₹)'),
        gap(Sp.lg),
        if (api.can('pricing')) PillBtn('Save prices', kind: BtnKind.dark, expand: true, loading: _saving, onTap: _save),
      ]);
}
