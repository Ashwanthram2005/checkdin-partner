import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

const _amenities = [
  'Free Wi-Fi', 'Air Conditioning', 'Power Backup', '24x7 Reception', 'Secure Parking', 'CCTV Security',
  'Laundry Service', 'Lift / Elevator', 'Restaurant', 'Room Service', 'Hot Water', 'Daily Housekeeping',
  'Luggage Storage', 'Airport Pickup', 'Doctor on Call', 'Banquet Hall', 'Mini Fridge', 'Television',
];

class PhotosScreen extends StatefulWidget {
  const PhotosScreen({super.key});
  @override
  State<PhotosScreen> createState() => _PhotosScreenState();
}

class _PhotosScreenState extends State<PhotosScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() job, String done, Future<void> Function() reload) async {
    if (_busy) return;
    setState(() => _busy = true);
    await attempt(context, job, done: done);
    if (!mounted) return;
    setState(() => _busy = false);
    await reload();
  }

  Future<void> _add(Future<void> Function() reload) async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 80);
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    if (bytes.length > 5 * 1024 * 1024) return toast(context, 'Choose a photo under 5 MB');
    final type = file.name.toLowerCase().endsWith('.png') ? 'png' : 'jpeg';
    await _run(() => post('$propertyPath/photos', {'dataUrl': 'data:image/$type;base64,${base64Encode(bytes)}', 'name': file.name}),
        'Photo added', reload);
  }

  Widget _image(String url) {
    Widget broken(BuildContext c, Object e, StackTrace? s) => const PhotoPlaceholder(label: '');
    if (url.startsWith('data:')) {
      final data = Uri.tryParse(url)?.data;
      if (data != null) return Image.memory(data.contentAsBytes(), height: 180, width: double.infinity, fit: BoxFit.cover, errorBuilder: broken);
    }
    return Image.network(url, height: 180, width: double.infinity, fit: BoxFit.cover, errorBuilder: broken);
  }

  @override
  Widget build(BuildContext context) {
    final editable = api.can('listing');
    return Loader<Map<String, dynamic>>(
      title: 'Photos & amenities',
      load: getSettings,
      builder: (context, s, reload) {
        final photos = s['images'] is List ? s['images'] as List : const [];
        final chosen = {for (final a in (s['amenities'] is List ? s['amenities'] as List : const [])) '$a'};
        return [
          if (_busy) const LinearProgressIndicator(),
          if (photos.isEmpty) empty('No photos yet', Icons.photo_library_rounded),
          for (final p in photos)
            Builder(builder: (context) {
              final map = p is Map ? p : {'url': p};
              final url = '${map['url'] ?? map['src'] ?? map['dataUrl'] ?? ''}';
              final id = '${map['id'] ?? map['photoId'] ?? url}';
              final cover = map['cover'] == true || map['isCover'] == true || map['is_cover'] == true;
              return Padding(
                padding: const EdgeInsets.only(bottom: Sp.md),
                child: WhiteCard(
                  padding: const EdgeInsets.all(Sp.sm),
                  child: Column(children: [
                    ClipRRect(borderRadius: BorderRadius.circular(R.lg), child: _image(url)),
                    if (editable)
                      Row(children: [
                        if (cover)
                          const Padding(padding: EdgeInsets.all(Sp.md), child: Tag('Cover'))
                        else
                          TextButton(
                              onPressed: () => _run(() => post('$propertyPath/photos/cover', {'photoId': id}), 'Cover changed', reload),
                              child: const Text('Set as cover')),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Delete photo',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () async {
                            final yes = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(title: const Text('Delete this photo?'), actions: [
                                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
                                TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
                              ]),
                            );
                            if (yes == true) await _run(() => delete('$propertyPath/photos/${Uri.encodeComponent(id)}'), 'Photo deleted', reload);
                          },
                        ),
                      ]),
                  ]),
                ),
              );
            }),
          if (editable && photos.length < 20) PillBtn('Add photo', kind: BtnKind.dark, expand: true, onTap: () => _add(reload)),
          const SectionLabel('Amenities'),
          Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
            for (final a in {..._amenities, ...chosen})
              FilterChip(
                label: Text(a),
                selected: chosen.contains(a),
                selectedColor: C.limeBg,
                onSelected: !editable
                    ? null
                    : (on) => _run(
                        () => saveSettings({'amenities': on ? [...chosen, a] : chosen.where((x) => x != a).toList()}), 'Saved', reload),
              ),
          ]),
        ];
      },
    );
  }
}
