import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/data.dart';
import '../../core/theme.dart';

final _notifsProvider = StreamProvider<List<Json>>((ref) async* {
  final uid = db.auth.currentUser?.id;
  if (uid == null) { yield []; return; }
  Future<List<Json>> load() async => List<Json>.from(await db.from('notifications').select().eq('user_id', uid).isFilter('archived_at', null).order('created_at', ascending: false).limit(100));
  yield await load();
  yield* db.from('notifications').stream(primaryKey: ['id']).eq('user_id', uid).asyncMap((_) => load());
});

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  String? _route(String? link) {
    if (link == null) return null;
    final u = Uri.tryParse(link);
    if (u == null) return null;
    if (u.host == 'plant' && u.pathSegments.isNotEmpty) return '/plant/${u.pathSegments.first}';
    if (u.host == 'checklist') return '/';
    return '/';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(_notifsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Notificaciones'), actions: [
        TextButton(onPressed: () async { await db.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('user_id', db.auth.currentUser!.id).isFilter('read_at', null); }, child: const Text('Marcar leídas')),
      ]),
      body: n.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(friendlyError(e))),
        data: (l) => l.isEmpty ? const Center(child: Text('Sin notificaciones.')) : ListView.separated(itemCount: l.length, separatorBuilder: (_, __) => const Divider(height: 1), itemBuilder: (_, i) {
          final x = l[i], unread = x['read_at'] == null;
          return Dismissible(key: ValueKey(x['id']), background: Container(color: CC.graphite2, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Icon(Icons.archive_outlined)), direction: DismissDirection.endToStart,
            onDismissed: (_) => db.from('notifications').update({'archived_at': DateTime.now().toUtc().toIso8601String()}).eq('id', x['id']),
            child: ListTile(
              leading: Icon(unread ? Icons.circle : Icons.circle_outlined, size: 12, color: unread ? CC.emerald : CC.gray),
              title: Text(x['title'], style: TextStyle(fontWeight: unread ? FontWeight.w700 : FontWeight.w400)),
              subtitle: Text('${x['body'] ?? ''}\n${DateFormat('d/M HH:mm').format(DateTime.parse(x['created_at']).toLocal())}'), isThreeLine: true,
              onTap: () async {
                await db.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', x['id']);
                final r = _route(x['deep_link']); if (r != null && context.mounted) context.go(r);
              }));
        }),
      ),
    );
  }
}
