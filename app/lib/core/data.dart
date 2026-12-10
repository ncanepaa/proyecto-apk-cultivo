import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final db = Supabase.instance.client;
typedef Json = Map<String, dynamic>;

String isoDay(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Sesión actual (se actualiza al iniciar/cerrar sesión).
final authStateProvider = StreamProvider<AuthState>((ref) => db.auth.onAuthStateChange);

/// Espacios a los que pertenece el usuario (el propio y los compartidos).
final workspacesProvider = FutureProvider<List<Json>>((ref) async {
  ref.watch(authStateProvider);
  if (db.auth.currentUser == null) return [];
  final rows = await db.from('workspace_members').select('role, workspaces(id, name, timezone)').eq('user_id', db.auth.currentUser!.id);
  return rows.map<Json>((r) => {...(r['workspaces'] as Json), 'role': r['role']}).toList();
});

final selectedWorkspaceIdProvider = StateProvider<String?>((ref) => null);

final currentWorkspaceProvider = Provider<AsyncValue<Json?>>((ref) {
  final all = ref.watch(workspacesProvider);
  final sel = ref.watch(selectedWorkspaceIdProvider);
  return all.whenData((l) => l.isEmpty ? null : l.firstWhere((w) => w['id'] == sel, orElse: () => l.first));
});

bool canEdit(Json? ws) => ws != null && (ws['role'] == 'admin' || ws['role'] == 'editor');

/// Plantas con edad y semana calculadas por la base (fecha de brote como referencia).
final plantsProvider = StreamProvider<List<Json>>((ref) async* {
  final ws = ref.watch(currentWorkspaceProvider).valueOrNull;
  if (ws == null) { yield []; return; }
  // Realtime: cualquier cambio de plantas de este espacio refresca la lista.
  yield* db.from('plants').stream(primaryKey: ['id']).eq('workspace_id', ws['id']).asyncMap((_) async {
    return List<Json>.from(await db.from('plants_with_age_v2').select().eq('workspace_id', ws['id']).isFilter('deleted_at', null).order('created_at'));
  });
});

/// Actividades del día (sincronizadas en tiempo real entre usuarios).
final todayEventsProvider = StreamProvider<List<Json>>((ref) async* {
  final ws = ref.watch(currentWorkspaceProvider).valueOrNull;
  if (ws == null) { yield []; return; }
  final today = isoDay(DateTime.now());
  yield* db.from('schedule_events').stream(primaryKey: ['id']).eq('workspace_id', ws['id']).asyncMap((_) async {
    return List<Json>.from(await db.from('schedule_events')
        .select('*, plants(name), fertilizer_products(name)')
        .eq('workspace_id', ws['id']).eq('scheduled_date', today).isFilter('deleted_at', null).order('created_at'));
  });
});

/// URL firmada de una foto privada (válida 1 h).
final signedUrlProvider = FutureProvider.family<String?, String>((ref, path) async {
  try { return await db.storage.from('plant-photos').createSignedUrl(path, 3600); } catch (_) { return null; }
});

/// Mensaje legible a partir de errores de la base (códigos definidos en las migraciones).
String friendlyError(Object e) {
  final m = e.toString();
  const map = {
    'ALREADY_DONE': 'Esta actividad ya fue confirmada.', 'NOT_FOUND': 'No encontrada o sin permiso.',
    'PAST_DATE': 'No se puede reprogramar a una fecha pasada.', 'LAST_ADMIN': 'Debe quedar al menos un administrador.',
    'FORBIDDEN': 'No tenés permiso para esta acción.', 'row-level security': 'No tenés permiso para esta acción.',
    'INVITE_INVALID': 'La invitación no es válida o venció.',
  };
  for (final k in map.keys) { if (m.contains(k)) return map[k]!; }
  return 'Ocurrió un error. Reintentá en unos instantes.';
}
