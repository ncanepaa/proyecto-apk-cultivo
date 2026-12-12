import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data.dart';

final _productsProvider = FutureProvider.family<List<Json>, String>((ref, workspaceId) async {
  final rows = await db.from('fertilizer_products').select()
      .eq('workspace_id', workspaceId).isFilter('deleted_at', null).order('name');
  return List<Json>.from(rows);
});

class ProductsPage extends ConsumerStatefulWidget {
  const ProductsPage({super.key});
  @override
  ConsumerState<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends ConsumerState<ProductsPage> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(currentWorkspaceProvider).valueOrNull;
    if (workspace == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Productos')),
        body: const Center(child: Text('No hay un espacio seleccionado.')),
      );
    }
    final workspaceId = workspace['id'] as String;
    final editable = canEdit(workspace);
    final products = ref.watch(_productsProvider(workspaceId));
    return Scaffold(
      appBar: AppBar(title: const Text('Productos del espacio')),
      floatingActionButton: editable
          ? FloatingActionButton.extended(
              onPressed: () => _editProduct(context, workspaceId),
              icon: const Icon(Icons.add),
              label: const Text('Agregar producto'),
            )
          : null,
      body: products.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Padding(
          padding: const EdgeInsets.all(24), child: Text(friendlyError(error)),
        )),
        data: (rows) {
          final filtered = rows.where((p) {
            final query = _filter.trim().toLowerCase();
            if (query.isEmpty) return true;
            return '${p['name']} ${p['brand'] ?? ''}'.toLowerCase().contains(query);
          }).toList();
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(_productsProvider(workspaceId)),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
              children: [
                const Text(
                  'Guardá los productos que usa tu espacio. La app no calcula dosis ni mantiene inventario.',
                ),
                const SizedBox(height: 16),
                TextField(
                  onChanged: (value) => setState(() => _filter = value),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search), labelText: 'Buscar por nombre o marca',
                  ),
                ),
                const SizedBox(height: 12),
                if (filtered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Column(children: [
                      const Icon(Icons.inventory_2_outlined, size: 42),
                      const SizedBox(height: 10),
                      Text(rows.isEmpty ? 'Todavía no hay productos.' : 'No hay resultados.'),
                      if (rows.isEmpty && editable) ...[
                        const SizedBox(height: 4),
                        const Text('Agregá los nombres y unidades que querés registrar.'),
                      ],
                    ]),
                  )
                else
                  for (final product in filtered)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.science_outlined)),
                        title: Text(product['name'] as String),
                        subtitle: Text([
                          if ((product['brand'] as String?)?.isNotEmpty == true) product['brand'],
                          product['unit'] ?? 'ml/L',
                          if ((product['description'] as String?)?.isNotEmpty == true) product['description'],
                        ].join(' · '), maxLines: 3, overflow: TextOverflow.ellipsis),
                        trailing: editable
                            ? PopupMenuButton<String>(
                                onSelected: (action) => action == 'edit'
                                    ? _editProduct(context, workspaceId, existing: product)
                                    : _archiveProduct(context, workspaceId, product),
                                itemBuilder: (_) => const [
                                  PopupMenuItem(value: 'edit', child: Text('Editar')),
                                  PopupMenuItem(value: 'archive', child: Text('Archivar')),
                                ],
                              )
                            : null,
                      ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _editProduct(BuildContext context, String workspaceId, {Json? existing}) async {
    final name = TextEditingController(text: existing?['name'] as String? ?? '');
    final brand = TextEditingController(text: existing?['brand'] as String? ?? '');
    final description = TextEditingController(text: existing?['description'] as String? ?? '');
    final instructions = TextEditingController(text: existing?['instructions'] as String? ?? '');
    final formKey = GlobalKey<FormState>();
    var unit = existing?['unit'] as String? ?? 'ml/L';
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Nuevo producto' : 'Editar producto'),
          content: SizedBox(
            width: 480,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(
                    controller: name, maxLength: 120,
                    decoration: const InputDecoration(labelText: 'Nombre *'),
                    validator: (value) => value == null || value.trim().isEmpty ? 'Ingresá un nombre.' : null,
                  ),
                  const SizedBox(height: 8),
                  TextField(controller: brand, maxLength: 100,
                      decoration: const InputDecoration(labelText: 'Marca (opcional)')),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: unit,
                    decoration: const InputDecoration(labelText: 'Unidad de referencia'),
                    items: const [
                      DropdownMenuItem(value: 'ml/L', child: Text('ml/L')),
                      DropdownMenuItem(value: 'ml', child: Text('ml')),
                      DropdownMenuItem(value: 'L', child: Text('L')),
                      DropdownMenuItem(value: 'g', child: Text('g')),
                      DropdownMenuItem(value: 'kg', child: Text('kg')),
                      DropdownMenuItem(value: 'unidad', child: Text('unidad')),
                    ],
                    onChanged: (value) { if (value != null) setDialogState(() => unit = value); },
                  ),
                  const SizedBox(height: 8),
                  TextField(controller: description, maxLength: 500, maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Descripción (opcional)')),
                  const SizedBox(height: 8),
                  TextField(controller: instructions, maxLength: 1000, maxLines: 3,
                      decoration: const InputDecoration(labelText: 'Notas propias (opcional)')),
                  const SizedBox(height: 8),
                  const Text(
                    'Las notas son tuyas. No se convierten en indicaciones automáticas y no sustituyen la etiqueta del fabricante.',
                    style: TextStyle(fontSize: 12),
                  ),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () { if (formKey.currentState?.validate() ?? false) Navigator.pop(dialogContext, true); },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      final values = {
        'name': name.text.trim(),
        'brand': brand.text.trim().isEmpty ? null : brand.text.trim(),
        'unit': unit,
        'description': description.text.trim().isEmpty ? null : description.text.trim(),
        'instructions': instructions.text.trim().isEmpty ? null : instructions.text.trim(),
      };
      try {
        if (existing == null) {
          await db.from('fertilizer_products').insert({
            ...values, 'workspace_id': workspaceId, 'created_by': db.auth.currentUser?.id,
          });
        } else {
          await db.from('fertilizer_products').update(values)
              .eq('workspace_id', workspaceId).eq('id', existing['id']);
        }
        ref.invalidate(_productsProvider(workspaceId));
      } catch (error) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(error))),
        );
      }
    }
    name.dispose();
    brand.dispose();
    description.dispose();
    instructions.dispose();
  }

  Future<void> _archiveProduct(BuildContext context, String workspaceId, Json product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Archivar producto'),
        content: const Text('Dejará de aparecer para nuevas actividades. Los registros anteriores se conservan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Archivar')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await db.from('fertilizer_products').update({
        'deleted_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('workspace_id', workspaceId).eq('id', product['id']);
      ref.invalidate(_productsProvider(workspaceId));
    } catch (error) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(error))),
      );
    }
  }
}

