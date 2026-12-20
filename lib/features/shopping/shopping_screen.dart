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
                            const Text('No hay listas de compras'),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              key: const Key('new_shopping_list_button'),
                              onPressed: _openNewListDialog,
                              icon: const Icon(Icons.add),
                              label: const Text('Crear primera lista'),
                            ),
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
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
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
                        ActionChip(
                          key: const Key('new_shopping_list_button'),
                          avatar: const Icon(Icons.add, size: 16),
                          label: const Text('Nueva lista'),
                          onPressed: _openNewListDialog,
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
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    activeList.name,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${state.purchasedCountForList(activeList.id)}/${activeItems.length} comprados',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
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
                              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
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
      floatingActionButton: activeList == null
          ? null
          : FloatingActionButton(
              key: const Key('add_shopping_item_button'),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const _AddShoppingItemDialog(),
              ),
              child: const Icon(Icons.add),
            ),
    );
  }

  void _openNewListDialog() {
    showDialog<void>(
      context: context,
      builder: (_) => const _CreateShoppingListDialog(),
    );
  }
}

class _CreateShoppingListDialog extends ConsumerStatefulWidget {
  const _CreateShoppingListDialog();

  @override
  ConsumerState<_CreateShoppingListDialog> createState() =>
      _CreateShoppingListDialogState();
}

class _CreateShoppingListDialogState
    extends ConsumerState<_CreateShoppingListDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  bool _submitting = false;
  String? _error;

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
      await ref
          .read(shoppingControllerProvider.notifier)
          .createList(_nameController.text.trim());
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
          _error = 'No se pudo crear la lista';
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nueva lista'),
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
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _AddShoppingItemDialog extends ConsumerStatefulWidget {
  const _AddShoppingItemDialog();

  @override
  ConsumerState<_AddShoppingItemDialog> createState() =>
      _AddShoppingItemDialogState();
}

class _AddShoppingItemDialogState
    extends ConsumerState<_AddShoppingItemDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _qtyController = TextEditingController(text: '1');
  String _unit = shoppingUnits.first;
  String _category = shoppingCategories.first;
  bool _submitting = false;
  String? _error;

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

    try {
      await ref
          .read(shoppingControllerProvider.notifier)
          .addItem(
            CreateShoppingItemInput(
              itemName: _nameController.text.trim(),
              quantity: quantity,
              category: _category,
            ),
          );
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
          _error = 'No se pudo agregar el ítem';
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Agregar ítem'),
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
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
