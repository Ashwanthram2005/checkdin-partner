import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

class ReviewsScreen extends StatelessWidget {
  const ReviewsScreen({super.key});

  Future<void> _reply(BuildContext context, String id, Future<void> Function() reload) async {
    var text = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Your reply'),
        content: TextField(autofocus: true, maxLength: 500, maxLines: 4, onChanged: (v) => text = v),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Post reply')),
        ],
      ),
    );
    if (ok != true || text.trim().isEmpty || !context.mounted) return;
    await attempt(context, () => post('/api/partner/reviews/${Uri.encodeComponent(id)}/reply', {'reply': text.trim()}), done: 'Reply posted');
    await reload();
  }

  @override
  Widget build(BuildContext context) => Loader<List<Map<String, dynamic>>>(
        title: 'Reviews',
        load: () => getList('/api/partner/reviews'),
        builder: (context, reviews, reload) => [
          if (reviews.isEmpty) empty('No reviews yet', Icons.star_rounded),
          for (final r in reviews)
            Padding(
              padding: const EdgeInsets.only(bottom: Sp.md),
              child: WhiteCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text('${r['customer_name'] ?? r['guest_name'] ?? 'Guest'}', style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w800))),
                    RatingBadge('${r['rating'] ?? '-'}'),
                  ]),
                  gap(Sp.sm),
                  Text('${r['body'] ?? r['comment'] ?? ''}'),
                  gap(Sp.sm),
                  if ('${r['response'] ?? ''}'.isNotEmpty)
                    Text('Your reply: ${r['response']}', style: TextStyle(color: C.muted))
                  else if (api.can('bookings'))
                    TapLink('Reply', onTap: () => _reply(context, '${r['id']}', reload)),
                ]),
              ),
            ),
        ],
      );
}
