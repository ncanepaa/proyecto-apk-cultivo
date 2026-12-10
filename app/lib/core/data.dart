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
  // La tabla plants es la fuente principal; no depender de una vista
  // versionada que puede no estar publicada todavía en Supabase.
  yield* db.from('plants').stream(primaryKey: ['id']).eq('workspace_id', ws['id']).asyncMap((_) async {
    final records = List<Json>.from(await db.from('plants')
      .select().eq('workspace_id', ws['id'])
      .isFilter('deleted_at', null).order('created_at'));
    final today = DateTime.now();
    final day = DateTime.utc(today.year, today.month, today.day);
    return records.map((plant) {
      final sprout = DateTime.tryParse('${plant['sprout_date'] ?? ''}');
      final age = sprout == null ? 0 :
        day.difference(DateTime.utc(sprout.year, sprout.month, sprout.day)).inDays;
      return <String, dynamic>{
        ...plant,
        'age_days': age,
        'week_number': (age < 0 ? 0 : age) ~/ 7 + 1,
      };
    }).toList();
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
  if (e is PostgrestException) {
    final code = e.code == null ? '' : ' (${e.code})';
    // Proporcionar un error diagnosticable sin mostrar URLs, claves ni tokens.
    if (e.code == '42P01' || e.code == 'PGRST205') {
      return 'Falta una tabla en Supabase$code. Revisá las migraciones.';
    }
    if (e.code == '42703') {
      return 'Falta una columna en Supabase$code. Revisá las migraciones.';
    }
    return 'Error de base de datos$code: ${e.message}';
  }
  return 'Ocurrió un error: ${e.runtimeType}. Reintentá.';
}
