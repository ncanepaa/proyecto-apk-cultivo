import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data.dart';

final _membersProvider = FutureProvider.family<List<Json>, String>((ref, id) async {
  final rows = await db
      .from('workspace_members')
      .select('user_id, role, created_at, profiles(display_name, email)')
      .eq('workspace_id', id)
      .order('created_at');
  return List<Json>.from(rows);
});

class WorkspaceManagementPage extends ConsumerWidget {
  const WorkspaceManagementPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(currentWorkspaceProvider).valueOrNull;
    if (workspace == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Compartir espacio')),
        body: const Center(child: Text('No hay un espacio seleccionado.')),
      );
    }

    final id = workspace['id'] as String;
    final isAdmin = workspace['role'] == 'admin';
    final members = ref.watch(_membersProvider(id));
    return Scaffold(
      appBar: AppBar(title: const Text('Compartir espacio')),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () => _createInvite(context, ref, id),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Invitar'),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(workspace['name'] as String,
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 6),
                  const Text(
                    'Compartí este espacio para que otras personas puedan seguir las mismas plantas. El rol define qué pueden modificar.',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => _acceptInvite(context, ref),
                    icon: const Icon(Icons.key_outlined),
                    label: const Text('Ingresar código de invitación'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('Miembros', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          members.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => Text(friendlyError(error)),
            data: (rows) => Column(
              children: [
                for (final row in rows)
                  _MemberTile(
                    row: row,
                    canManage: isAdmin,
                    isMe: row['user_id'] == db.auth.currentUser?.id,
                    onRoleChanged: (role) => _changeRole(
                      context, ref, id, row['user_id'] as String, role,
                    ),
                    onRemove: () => _removeMember(
                      context, ref, id, row['user_id'] as String,
                    ),
                  ),
              ],
            ),
          ),
          if (isAdmin) ...[
            const SizedBox(height: 16),
            const Text(
              'Los editores pueden actualizar plantas y actividades. Los observadores solo pueden consultar. La administración del espacio queda reservada a sus administradores.',
              style: TextStyle(fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _createInvite(BuildContext context, WidgetRef ref, String workspaceId) async {
    final email = TextEditingController();
    var role = 'viewer';
    final input = await showDialog<({String email, String role})>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Invitar a una persona'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                textCapitalization: TextCapitalization.none,
                decoration: const InputDecoration(labelText: 'Correo electrónico'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: role,
                decoration: const InputDecoration(labelText: 'Permisos'),
                items: const [
                  DropdownMenuItem(value: 'viewer', child: Text('Observador')),
                  DropdownMenuItem(value: 'editor', child: Text('Editor')),
                ],
                onChanged: (value) {
                  if (value != null) setDialogState(() => role = value);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final address = email.text.trim().toLowerCase();
                if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address)) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(content: Text('Ingresá un correo válido.')),
                  );
                  return;
                }
                Navigator.pop(dialogContext, (email: address, role: role));
              },
              child: const Text('Crear código'),
            ),
          ],
        ),
      ),
    );
    email.dispose();
    if (input == null) return;

    try {
      final token = await db.rpc('create_invite', params: {
        'p_workspace': workspaceId,
        'p_email': input.email,
        'p_role': input.role,
      }) as String;
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Código listo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Enviáselo a ${input.email}. Solo esa cuenta podrá aceptarlo y vence en 7 días.'),
              const SizedBox(height: 12),
              SelectableText(token, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: token));
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(content: Text('Código copiado.')),
                    );
                  }
                },
                icon: const Icon(Icons.copy),
                label: const Text('Copiar código'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Listo')),
          ],
        ),
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(error))),
        );
      }
    }
  }

  Future<void> _acceptInvite(BuildContext context, WidgetRef ref) async {
    final token = TextEditingController();
    final accepted = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Aceptar invitación'),
        content: TextField(
          controller: token,
          decoration: const InputDecoration(labelText: 'Código de invitación'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, token.text.trim()),
            child: const Text('Aceptar'),
          ),
        ],
      ),
    );
    token.dispose();
    if (accepted == null || accepted.isEmpty) return;
    try {
      final workspaceId = await db.rpc('accept_invite', params: {'p_token': accepted}) as String;
      ref.invalidate(workspacesProvider);
      ref.read(selectedWorkspaceIdProvider.notifier).state = workspaceId;
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ya tenés acceso al espacio compartido.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(error))),
        );
      }
    }
  }

  Future<void> _changeRole(
    BuildContext context, WidgetRef ref, String workspaceId, String userId, String role,
  ) async {
    try {
      await db.from('workspace_members').update({'role': role})
          .eq('workspace_id', workspaceId).eq('user_id', userId);
      ref.invalidate(_membersProvider(workspaceId));
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(error))));
      }
    }
  }

  Future<void> _removeMember(
    BuildContext context, WidgetRef ref, String workspaceId, String userId,
  ) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Quitar acceso'),
        content: const Text('La persona dejará de ver las plantas y actividades de este espacio.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Quitar')),
        ],
      ),
    );
    if (remove != true) return;
    try {
      await db.from('workspace_members').delete()
          .eq('workspace_id', workspaceId).eq('user_id', userId);
      ref.invalidate(_membersProvider(workspaceId));
      ref.invalidate(workspacesProvider);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(error))));
      }
    }
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({
    required this.row,
    required this.canManage,
    required this.isMe,
    required this.onRoleChanged,
    required this.onRemove,
  });

  final Json row;
  final bool canManage;
  final bool isMe;
  final ValueChanged<String> onRoleChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final profile = row['profiles'] as Json? ?? {};
    final name = (profile['display_name'] as String?)?.trim();
    final email = profile['email'] as String?;
    final role = row['role'] as String;
    final label = role == 'admin' ? 'Administrador' : role == 'editor' ? 'Editor' : 'Observador';
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: Text((name?.isNotEmpty == true ? name![0] : email?.isNotEmpty == true ? email![0] : '?').toUpperCase())),
        title: Text(name?.isNotEmpty == true ? name! : email ?? 'Miembro'),
        subtitle: Text(isMe ? '$label · Vos' : email == null ? label : '$email · $label'),
        trailing: canManage && role != 'admin'
            ? PopupMenuButton<String>(
                tooltip: 'Administrar miembro',
                onSelected: (value) {
                  if (value == 'remove') {
                    onRemove();
                  } else {
                    onRoleChanged(value);
                  }
                },
                itemBuilder: (_) => [
                  if (role != 'editor') const PopupMenuItem(value: 'editor', child: Text('Hacer editor')),
                  if (role != 'viewer') const PopupMenuItem(value: 'viewer', child: Text('Hacer observador')),
                  const PopupMenuDivider(),
                  const PopupMenuItem(value: 'remove', child: Text('Quitar acceso')),
                ],
              )
            : null,
      ),
    );
  }
}

