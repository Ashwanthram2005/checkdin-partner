import 'package:flutter/material.dart';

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
        load: () async => (await getMap('/api/partner/pricing'), await getList('/api/partner/pricing-rules')),
        builder: (context, d, reload) => [_PricingForm(d.$1, d.$2, reload, key: ObjectKey(d.$1))],
      );
}

class _PricingForm extends StatefulWidget {
  final Map<String, dynamic> pricing;
  final List<Map<String, dynamic>> rules;
  final Future<void> Function() reload;
  const _PricingForm(this.pricing, this.rules, this.reload, {super.key});
  @override
  State<_PricingForm> createState() => _PricingFormState();
}

class _PricingFormState extends State<_PricingForm> {
  late final Map<String, TextEditingController> _text = {
    for (final k in [..._slots.values.map((s) => s.$1), 'extra_hour', 'weekend_surcharge'])
      k: TextEditingController(text: '${(num.tryParse('${widget.pricing[k] ?? 0}') ?? 0).round()}'),
  };
  late final Map<String, bool> _on = {for (final s in _slots.values) s.$2: widget.pricing[s.$2] != false};
  late final List<bool> _rules = [for (final r in widget.rules) r['active'] == true];
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  int _value(String k) => int.tryParse(_text[k]!.text) ?? 0;

  Future<void> _save() async {
    for (final e in _slots.entries) {
      if (_on[e.value.$2]! && _value(e.value.$1) <= 0) {
        toast(context, 'Set a price for ${e.key}, or turn it off');
        return;
      }
    }
    setState(() => _saving = true);
    await attempt(context, () async {
      await put('/api/partner/pricing', {
        for (final k in _text.keys) k: _value(k),
        ..._on,
        'fullday_check_in': widget.pricing['fullday_check_in'] ?? '12:00',
        'fullday_check_out': widget.pricing['fullday_check_out'] ?? '11:00',
      });
      if (widget.rules.isNotEmpty) {
        await put('/api/partner/pricing-rules', {
          'rules': [
            for (var i = 0; i < widget.rules.length; i++)
              {'rule_id': widget.rules[i]['rule_id'], 'adjustment': widget.rules[i]['adjustment'], 'active': _rules[i]}
          ]
        });
      }
    }, done: 'Prices saved');
    if (!mounted) return;
    setState(() => _saving = false);
    await widget.reload();
  }

  Widget _field(String k, String label) => TextField(
        controller: _text[k],
        keyboardType: TextInputType.number,
        enabled: api.can('pricing'),
        decoration: boxed(label),
      );

  @override
  Widget build(BuildContext context) {
    final editable = api.can('pricing');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      note('The current server treats these as prices before GST and adds GST for the guest.'),
      note('Day Use has two fixed slots, 9 AM to 9 PM and 9 PM to 9 AM. One price covers both.'),
      for (final e in _slots.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: Sp.md),
          child: Row(children: [
            Expanded(child: _field(e.value.$1, '${e.key} (₹)')),
            const SizedBox(width: Sp.md),
            BrandSwitch(value: _on[e.value.$2]!, onChanged: (v) {
              if (editable) setState(() => _on[e.value.$2] = v);
            }),
          ]),
        ),
      _field('extra_hour', 'Extra hour (₹)'),
      gap(),
      _field('weekend_surcharge', 'Weekend surcharge (%)'),
      if (widget.rules.isNotEmpty) const SectionLabel('Dynamic rules'),
      for (var i = 0; i < widget.rules.length; i++)
        tile(Icons.bolt_rounded, '${widget.rules[i]['label'] ?? 'Rule'}',
            sub: '${widget.rules[i]['window_label'] ?? ''} · ${widget.rules[i]['adjustment']}%',
            trailing: BrandSwitch(value: _rules[i], onChanged: (v) {
              if (editable) setState(() => _rules[i] = v);
            })),
      gap(Sp.lg),
      if (editable) PillBtn('Save prices', kind: BtnKind.dark, expand: true, loading: _saving, onTap: _save),
    ]);
  }
}
