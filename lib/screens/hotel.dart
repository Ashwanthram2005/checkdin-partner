import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

const _fields = {
  'name': 'Property name',
  'description': 'Description',
  'address': 'Address',
  'city': 'City',
  'state': 'State',
  'pincode': 'PIN code',
  'mapsUrl': 'Map link',
  'contactPhone': 'Contact phone',
  'contactEmail': 'Contact email',
};

/// The server accepts only these names.
const indianStates = [
  'Andaman and Nicobar Islands', 'Andhra Pradesh', 'Arunachal Pradesh', 'Assam', 'Bihar', 'Chandigarh', 'Chhattisgarh', //
  'Dadra and Nagar Haveli and Daman and Diu', 'Delhi', 'Goa', 'Gujarat', 'Haryana', 'Himachal Pradesh', 'Jammu and Kashmir',
  'Jharkhand', 'Karnataka', 'Kerala', 'Ladakh', 'Lakshadweep', 'Madhya Pradesh', 'Maharashtra', 'Manipur', 'Meghalaya', 'Mizoram',
  'Nagaland', 'Odisha', 'Puducherry', 'Punjab', 'Rajasthan', 'Sikkim', 'Tamil Nadu', 'Telangana', 'Tripura', 'Uttar Pradesh',
  'Uttarakhand', 'West Bengal',
];

class HotelScreen extends StatelessWidget {
  const HotelScreen({super.key});
  @override
  Widget build(BuildContext context) => Loader<Map<String, dynamic>>(
        title: 'Hotel details',
        load: getSettings,
        builder: (context, s, reload) => [_HotelForm(s, reload, key: ObjectKey(s))],
      );
}

class _HotelForm extends StatefulWidget {
  final Map<String, dynamic> s;
  final Future<void> Function() reload;
  const _HotelForm(this.s, this.reload, {super.key});
  @override
  State<_HotelForm> createState() => _HotelFormState();
}

class _HotelFormState extends State<_HotelForm> {
  late final Map<String, TextEditingController> _text = {
    for (final k in _fields.keys) k: TextEditingController(text: '${widget.s[k] ?? ''}'),
  };
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// The same rules the partner website uses.
  String? _problem() {
    String v(String k) => _text[k]!.text.trim();
    if (v('name').isEmpty) return 'Property name cannot be empty';
    if (v('contactEmail').isNotEmpty && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v('contactEmail'))) return 'Enter a valid email';
    if (v('pincode').isNotEmpty && !RegExp(r'^\d{6}$').hasMatch(v('pincode'))) return 'PIN code must be 6 digits';
    if (v('contactPhone').isNotEmpty && !RegExp(r'^[+\d][\d\s-]{7,15}$').hasMatch(v('contactPhone'))) return 'Enter a valid contact number';
    if (v('mapsUrl').isNotEmpty && !v('mapsUrl').startsWith('http')) return 'Map link must start with http';
    if (v('description').length > 600) return 'Description must be 600 characters or fewer';
    return null;
  }

  Future<void> _save() async {
    final problem = _problem();
    if (problem != null) return toast(context, problem);
    final patch = <String, Object?>{
      for (final e in _text.entries)
        if (e.value.text.trim() != '${widget.s[e.key] ?? ''}') e.key: e.value.text.trim(),
    };
    if (patch.isEmpty) return toast(context, 'Nothing to save');
    setState(() => _saving = true);
    await attempt(context, () => saveSettings(patch), done: 'Hotel details saved');
    if (!mounted) return;
    setState(() => _saving = false);
    await widget.reload();
  }

  @override
  Widget build(BuildContext context) {
    final editable = api.can('listing');
    final bank = asMap(widget.s['banking']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final e in _fields.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: Sp.md),
          child: e.key == 'state'
              ? DropdownButtonFormField<String>(
                  initialValue: indianStates.contains(_text['state']!.text) ? _text['state']!.text : null,
                  isExpanded: true,
                  decoration: boxed(e.value),
                  items: [for (final s in indianStates) DropdownMenuItem(value: s, child: Text(s, overflow: TextOverflow.ellipsis))],
                  onChanged: editable ? (v) => _text['state']!.text = v ?? '' : null,
                )
              : TextField(controller: _text[e.key], enabled: editable, maxLines: e.key == 'description' ? 4 : 1, decoration: boxed(e.value)),
        ),
      if (editable) PillBtn('Save', kind: BtnKind.dark, expand: true, loading: _saving, onTap: _save),
      if (api.isOwner) ...[
        const SectionLabel('Bank and tax (view only)'),
        WhiteCard(
        child: Column(children: [
          infoRow('Bank', '${bank['bankName'] ?? '—'} ••${bank['accountLast4'] ?? ''}'),
          infoRow('PAN', '${bank['panStatus'] ?? '—'}'),
          infoRow('GST', '${bank['gstStatus'] ?? '—'}'),
        ]),
      ),
        gap(),
        note('Change these on the partner website on a computer.'),
      ],
    ]);
  }
}
