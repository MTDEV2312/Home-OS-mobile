import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/shopping/shopping_controller.dart';
import 'package:home_os_mobile/features/shopping/shopping_gateway.dart';
import 'package:material_ui/material_ui.dart';

/// Screen displaying shopping lists and items for the active household.
class ShoppingScreen extends ConsumerStatefulWidget {
  const ShoppingScreen({super.key});

  @override
  ConsumerState<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends ConsumerState<ShoppingScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(shoppingControllerProvider);
      if (!state.isLoading) {
        ref.read(shoppingControllerProvider.notifier).refresh();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(shoppingControllerProvider);
    final lists = state.visibleLists;
    final activeList = state.activeList;
    final activeItems = state.activeItems;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      key: const Key('shopping_screen'),
      appBar: AppBar(
        title: const Text('Compras'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
        actions: [
          IconButton(
            key: const Key('shopping_refresh_button'),
            tooltip: 'Actualizar',
            onPressed: () =>
                ref.read(shoppingControllerProvider.notifier).refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state.pendingSyncCount > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: Container(
                  key: const Key('shopping_pending_sync_banner'),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.sync, size: 16, color: colors.onSurface),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          state.pendingSyncCount == 1
                              ? '1 cambio pendiente de sincronizar'
                              : '${state.pendingSyncCount} cambios pendientes de sincronizar',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (!state.isLoading)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: Row(
                  children: [
                    ChoiceChip(
                      key: const Key('shopping_filter_active'),
                      label: const Text('Activas'),
                      selected: !state.showArchived,
                      onSelected: (_) => ref
                          .read(shoppingControllerProvider.notifier)
                          .setShowArchived(false),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      key: const Key('shopping_filter_archived'),
                      label: const Text('Archivadas'),
                      selected: state.showArchived,
                      onSelected: (_) => ref
                          .read(shoppingControllerProvider.notifier)
                          .setShowArchived(true),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: state.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : lists.isEmpty
            ? RefreshIndicator(
                onRefresh: () =>
                    ref.read(shoppingControllerProvider.notifier).refresh(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(48),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              state.showArchived
                                  ? 'No hay listas archivadas'
                                  : 'No hay listas de compras',
                            ),
                            if (!state.showArchived) ...[
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                key: const Key('new_shopping_list_button'),
                                onPressed: _openListFormDialog,
                                icon: const Icon(Icons.add),
                                label: const Text('Crear primera lista'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                    child: Row(
                      children: [
                        for (final list in lists) ...[
                          ChoiceChip(
                            key: Key('shopping_list_chip_${list.id}'),
                            label: Text(
                              '${list.name} (${state.purchasedCountForList(list.id)}/${state.itemsForList(list.id).length})',
                            ),
                            selected: list.id == activeList?.id,
                            onSelected: (_) => ref
                                .read(shoppingControllerProvider.notifier)
                                .selectList(list.id),
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (!state.showArchived)
                          ActionChip(
                            key: const Key('new_shopping_list_button'),
                            avatar: const Icon(Icons.add, size: 16),
                            label: const Text('Nueva lista'),
                            onPressed: _openListFormDialog,
                          ),
                      ],
                    ),
                  ),
                  if (activeList != null)
                    Padding(
                      key: const Key('shopping_list_progress'),
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    activeList.name,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  key: const Key('rename_shopping_list_button'),
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Renombrar lista',
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                  ),
                                  onPressed: () =>
                                      _openListFormDialog(activeList),
                                ),
                                IconButton(
                                  key: const Key('archive_shopping_list_button'),
                                  visualDensity: VisualDensity.compact,
                                  tooltip: activeList.isArchived
                                      ? 'Restaurar lista'
                                      : 'Archivar lista',
                                  icon: Icon(
                                    activeList.isArchived
                                        ? Icons.unarchive_outlined
                                        : Icons.archive_outlined,
                                    size: 18,
                                  ),
                                  onPressed: () => ref
                                      .read(shoppingControllerProvider.notifier)
                                      .setListArchived(
                                        activeList,
                                        !activeList.isArchived,
                                      ),
                                ),
                                IconButton(
                                  key: const Key('delete_shopping_list_button'),
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Eliminar lista',
                                  icon: Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: colors.error,
                                  ),
                                  onPressed: () =>
                                      _confirmDeleteList(activeList),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${state.purchasedCountForList(activeList.id)}/${activeItems.length} comprados',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 8),
                            LinearProgressIndicator(
                              value: state.activeProgress,
                            ),
                          ],
                        ),
                      ),
                    ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () => ref
                          .read(shoppingControllerProvider.notifier)
                          .refresh(),
                      child: activeItems.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: const [
                                Padding(
                                  padding: EdgeInsets.all(48),
                                  child: Center(
                                    child: Text('No hay ítems en esta lista.'),
                                  ),
                                ),
                              ],
                            )
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
                              itemCount: activeItems.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final item = activeItems[index];
                                final quantityText = item.quantity?.trim();
                                final categoryText = item.category?.trim();

                                return Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: colors.surface,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: colors.outlineVariant,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Checkbox(
                                        key: Key(
                                          'shopping_item_toggle_${item.id}',
                                        ),
                                        value: item.isPurchased,
                                        onChanged: (_) => ref
                                            .read(
                                              shoppingControllerProvider
                                                  .notifier,
                                            )
                                            .toggleItemPurchased(item),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.itemName,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                    decoration: item.isPurchased
                                                        ? TextDecoration
                                                              .lineThrough
                                                        : null,
                                                  ),
                                            ),
                                            if (quantityText != null &&
                                                quantityText.isNotEmpty) ...[
                                              const SizedBox(height: 4),
                                              Text(
                                                quantityText,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: colors
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      if (categoryText != null &&
                                          categoryText.isNotEmpty) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colors.primaryContainer,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            categoryText,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color:
                                                      colors.onPrimaryContainer,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                      ],
                                      IconButton(
                                        key: Key('shopping_item_edit_${item.id}'),
                                        visualDensity: VisualDensity.compact,
                                        tooltip: 'Editar ítem',
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 18,
                                        ),
                                        onPressed: () => showDialog<void>(
                                          context: context,
                                          builder: (_) =>
                                              _ShoppingItemFormDialog(
                                                initialItem: item,
                                              ),
                                        ),
                                      ),
                                      IconButton(
                                        key: Key(
                                          'shopping_item_delete_${item.id}',
                                        ),
                                        visualDensity: VisualDensity.compact,
                                        tooltip: 'Eliminar ítem',
                                        icon: Icon(
                                          Icons.delete_outline,
                                          size: 18,
                                          color: colors.error,
                                        ),
                                        onPressed: () => ref
                                            .read(
                                              shoppingControllerProvider
                                                  .notifier,
                                            )
                                            .deleteItem(item),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: activeList == null || state.showArchived
          ? null
          : FloatingActionButton(
              key: const Key('add_shopping_item_button'),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const _ShoppingItemFormDialog(),
              ),
              child: const Icon(Icons.add),
            ),
    );
  }

  void _openListFormDialog([ShoppingListModel? initialList]) {
    showDialog<void>(
      context: context,
      builder: (_) => _ShoppingListFormDialog(initialList: initialList),
    );
  }

  Future<void> _confirmDeleteList(ShoppingListModel list) {
    final notifier = ref.read(shoppingControllerProvider.notifier);
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar lista'),
        content: Text(
          '¿Deseas eliminar la lista "${list.name}" y todos sus ítems?',
        ),
        actions: [
          TextButton(
            key: const Key('cancel_delete_list_button'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirm_delete_list_button'),
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await notifier.deleteList(list);
            },
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
  }
}

class _ShoppingListFormDialog extends ConsumerStatefulWidget {
  const _ShoppingListFormDialog({this.initialList});

  final ShoppingListModel? initialList;

  @override
  ConsumerState<_ShoppingListFormDialog> createState() =>
      _ShoppingListFormDialogState();
}

class _ShoppingListFormDialogState
    extends ConsumerState<_ShoppingListFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.initialList?.name ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final controller = ref.read(shoppingControllerProvider.notifier);
      if (widget.initialList == null) {
        await controller.createList(_nameController.text.trim());
      } else {
        await controller.renameList(
          widget.initialList!,
          _nameController.text.trim(),
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on ShoppingFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _submitting = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = widget.initialList == null
              ? 'No se pudo crear la lista'
              : 'No se pudo actualizar la lista';
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.initialList != null;
    return AlertDialog(
      title: Text(isEditing ? 'Editar lista' : 'Nueva lista'),
      content: SizedBox(
        width: 320,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('shopping_list_name_field'),
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Nombre'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'El nombre es requerido'
                    : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('save_shopping_list_button'),
          onPressed: _submitting ? null : _submit,
          child: Text(isEditing ? 'Guardar cambios' : 'Guardar'),
        ),
      ],
    );
  }
}

class _ShoppingItemFormDialog extends ConsumerStatefulWidget {
  const _ShoppingItemFormDialog({this.initialItem});

  final ShoppingItemModel? initialItem;

  @override
  ConsumerState<_ShoppingItemFormDialog> createState() =>
      _ShoppingItemFormDialogState();
}

class _ShoppingItemFormDialogState
    extends ConsumerState<_ShoppingItemFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _qtyController;
  late String _unit;
  late String _category;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final item = widget.initialItem;
    _nameController = TextEditingController(text: item?.itemName ?? '');
    final rawQty = item?.quantity?.trim() ?? '';
    if (rawQty.isEmpty) {
      _qtyController = TextEditingController(text: '1');
      _unit = shoppingUnits.first;
    } else {
      final parts = rawQty.split(RegExp(r'\s+'));
      _qtyController = TextEditingController(text: parts.first);
      final parsedUnit = parts.length > 1 ? parts.sublist(1).join(' ') : '';
      _unit = shoppingUnits.contains(parsedUnit)
          ? parsedUnit
          : shoppingUnits.first;
    }
    _category = shoppingCategories.contains(item?.category)
        ? item!.category!
        : shoppingCategories.first;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _qtyController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    final rawQty = _qtyController.text.trim();
    final quantity = rawQty.isEmpty ? null : '$rawQty $_unit';
    final input = CreateShoppingItemInput(
      itemName: _nameController.text.trim(),
      quantity: quantity,
      category: _category,
    );

    try {
      final controller = ref.read(shoppingControllerProvider.notifier);
      if (widget.initialItem == null) {
        await controller.addItem(input);
      } else {
        await controller.updateItem(widget.initialItem!, input);
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on ShoppingFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _submitting = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = widget.initialItem == null
              ? 'No se pudo agregar el ítem'
              : 'No se pudo actualizar el ítem';
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.initialItem != null;
    return AlertDialog(
      title: Text(isEditing ? 'Editar ítem' : 'Agregar ítem'),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('shopping_item_name_field'),
                  controller: _nameController,
                  decoration: const InputDecoration(labelText: 'Producto'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'El producto es requerido'
                      : null,
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('shopping_item_qty_field'),
                        controller: _qtyController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Cantidad',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: const Key('shopping_item_unit_field'),
                        isExpanded: true,
                        initialValue: _unit,
                        decoration: const InputDecoration(labelText: 'Unidad'),
                        items: [
                          for (final unit in shoppingUnits)
                            DropdownMenuItem(value: unit, child: Text(unit)),
                        ],
                        onChanged: _submitting
                            ? null
                            : (value) {
                                if (value != null) {
                                  setState(() => _unit = value);
                                }
                              },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('shopping_item_category_field'),
                  isExpanded: true,
                  initialValue: _category,
                  decoration: const InputDecoration(labelText: 'Categoría'),
                  items: [
                    for (final category in shoppingCategories)
                      DropdownMenuItem(value: category, child: Text(category)),
                  ],
                  onChanged: _submitting
                      ? null
                      : (value) {
                          if (value != null) {
                            setState(() => _category = value);
                          }
                        },
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('save_shopping_item_button'),
          onPressed: _submitting ? null : _submit,
          child: Text(isEditing ? 'Guardar cambios' : 'Guardar'),
        ),
      ],
    );
  }
}
