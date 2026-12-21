import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/inventory/inventory_controller.dart';
import 'package:home_os_mobile/features/inventory/inventory_gateway.dart';
import 'package:material_ui/material_ui.dart';

/// Screen displaying household inventory stats, category filters, and items.
class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(inventoryControllerProvider);
      if (!state.isLoading) {
        ref.read(inventoryControllerProvider.notifier).refresh();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(inventoryControllerProvider);
    final controller = ref.read(inventoryControllerProvider.notifier);
    final items = state.filteredItems;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      key: const Key('inventory_screen'),
      appBar: AppBar(
        title: const Text('Inventario'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
        actions: [
          IconButton(
            key: const Key('inventory_refresh_button'),
            tooltip: 'Actualizar',
            onPressed: () => controller.refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('new_inventory_item_button'),
        tooltip: 'Nuevo producto',
        onPressed: () => _showItemDialog(context, state),
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: state.isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: () => controller.refresh(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
                  children: [
                    if (state.isOffline) ...[
                      Container(
                        key: const Key('inventory_offline_banner'),
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainer,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.cloud_off_outlined,
                              size: 16,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Modo sin conexión · Mostrando datos guardados',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (state.pendingSyncCount > 0) ...[
                      Container(
                        key: const Key('inventory_pending_sync_banner'),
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
                      const SizedBox(height: 12),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: _StatCard(
                            key: const Key('inventory_stat_total'),
                            label: 'Total',
                            value: '${state.totalCount}',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _StatCard(
                            key: const Key('inventory_stat_low'),
                            label: 'Stock bajo',
                            value: '${state.lowStockCount}',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _StatCard(
                            key: const Key('inventory_stat_expiring'),
                            label: 'Por vencer',
                            value: '${state.expiringCount}',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final category in state.availableCategories)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                key: Key('inventory_filter_$category'),
                                label: Text(category),
                                selected: state.selectedCategory == category,
                                onSelected: (_) =>
                                    controller.selectCategory(category),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (items.isEmpty)
                      Card(
                        elevation: 0,
                        color: colors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            'No hay productos en el inventario.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    else
                      for (final item in items) ...[
                        _InventoryItemCard(
                          key: Key('inventory_item_${item.id}'),
                          item: item,
                          status: state.statusFor(item),
                          onSendToShopping: () =>
                              _sendToShopping(context, item),
                          onEdit: () =>
                              _showItemDialog(context, state, item: item),
                          onDelete: () => _confirmDeleteItem(context, item),
                        ),
                        const SizedBox(height: 8),
                      ],
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _showItemDialog(
    BuildContext context,
    InventoryState state, {
    InventoryItemModel? item,
  }) async {
    final categoryNames = <String>{
      ...defaultInventoryCategories,
      for (final category in state.categories)
        if (category.name.trim().isNotEmpty) category.name.trim(),
      if (item?.categoryName != null && item!.categoryName!.trim().isNotEmpty)
        item.categoryName!.trim(),
    }.toList();

    await showDialog<void>(
      context: context,
      builder: (_) => _InventoryItemFormDialog(
        initialItem: item,
        categoryNames: categoryNames,
        onSubmit: (input) => item == null
            ? ref.read(inventoryControllerProvider.notifier).createItem(input)
            : ref
                  .read(inventoryControllerProvider.notifier)
                  .updateItem(item, input),
      ),
    );
  }

  Future<void> _confirmDeleteItem(
    BuildContext context,
    InventoryItemModel item,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar producto'),
        content: Text(
          '¿Deseas eliminar "${item.name}" del inventario?',
        ),
        actions: [
          TextButton(
            key: const Key('cancel_delete_inventory_button'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirm_delete_inventory_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(inventoryControllerProvider.notifier).deleteItem(item);
    }
  }

  Future<void> _sendToShopping(
    BuildContext context,
    InventoryItemModel item,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final listName = await ref
          .read(inventoryControllerProvider.notifier)
          .sendToShoppingList(item);
      if (!mounted) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text('"${item.name}" agregado a "$listName".')),
        );
    } catch (_) {
      if (!mounted) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text('No se pudo agregar "${item.name}" a compras.'),
          ),
        );
    }
  }
}

class _InventoryItemFormDialog extends StatefulWidget {
  const _InventoryItemFormDialog({
    this.initialItem,
    required this.categoryNames,
    required this.onSubmit,
  });

  final InventoryItemModel? initialItem;
  final List<String> categoryNames;
  final Future<void> Function(CreateInventoryItemInput input) onSubmit;

  @override
  State<_InventoryItemFormDialog> createState() =>
      _InventoryItemFormDialogState();
}

class _InventoryItemFormDialogState extends State<_InventoryItemFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _brandController;
  late final TextEditingController _quantityController;
  late final TextEditingController _minStockController;
  late final TextEditingController _expiryController;
  late final TextEditingController _locationController;

  late final List<String> _unitOptions;
  late String _selectedUnit;
  late String _selectedCategory;
  String? _error;
  bool _saving = false;

  static String _formatNumber(double value) {
    if (value == value.roundToDouble()) return '${value.toInt()}';
    return value.toString();
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initialItem;
    _nameController = TextEditingController(text: initial?.name ?? '');
    _brandController = TextEditingController(text: initial?.brand ?? '');
    _quantityController = TextEditingController(
      text: initial != null ? _formatNumber(initial.currentQuantity) : '1',
    );
    _minStockController = TextEditingController(
      text: initial != null ? _formatNumber(initial.minimumThreshold) : '1',
    );
    _expiryController = TextEditingController(
      text: initial?.expirationDate?.split('T').first ?? '',
    );
    _locationController = TextEditingController(
      text: initial != null ? (initial.location ?? '') : 'Alacena',
    );
    _unitOptions = <String>{
      ...inventoryUnits,
      if (initial != null && initial.unit.trim().isNotEmpty)
        initial.unit.trim(),
    }.toList();
    _selectedUnit = initial != null && initial.unit.trim().isNotEmpty
        ? initial.unit.trim()
        : inventoryUnits.first;
    final initialCategory = initial?.categoryName?.trim();
    _selectedCategory =
        initialCategory != null &&
            initialCategory.isNotEmpty &&
            widget.categoryNames.contains(initialCategory)
        ? initialCategory
        : (widget.categoryNames.isNotEmpty
              ? widget.categoryNames.first
              : defaultInventoryCategories.first);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _brandController.dispose();
    _quantityController.dispose();
    _minStockController.dispose();
    _expiryController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'El nombre del producto es obligatorio');
      return;
    }

    final quantity = double.tryParse(
      _quantityController.text.trim().replaceAll(',', '.'),
    );
    if (quantity == null || quantity < 0) {
      setState(() => _error = 'La cantidad debe ser mayor o igual a 0');
      return;
    }

    final minStock = double.tryParse(
      _minStockController.text.trim().replaceAll(',', '.'),
    );
    if (minStock == null || minStock < 0) {
      setState(() => _error = 'El stock mínimo debe ser mayor o igual a 0');
      return;
    }

    final expiry = _expiryController.text.trim();
    if (expiry.isNotEmpty && !_isValidIsoDate(expiry)) {
      setState(
        () => _error = 'La fecha de vencimiento debe usar formato AAAA-MM-DD',
      );
      return;
    }

    setState(() {
      _error = null;
      _saving = true;
    });

    try {
      await widget.onSubmit(
        CreateInventoryItemInput(
          name: name,
          brand: _brandController.text.trim(),
          currentQuantity: quantity,
          unit: _selectedUnit,
          minimumThreshold: minStock,
          categoryName: _selectedCategory,
          expirationDate: expiry.isEmpty ? null : expiry,
          location: _locationController.text.trim(),
        ),
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on InventoryFailure catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure.message;
          _saving = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'No se pudo guardar el producto';
          _saving = false;
        });
      }
    }
  }

  static bool _isValidIsoDate(String raw) {
    final datePart = raw.split('T').first;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(datePart);
    if (match == null) return false;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final parsed = DateTime(year, month, day);
    return parsed.year == year && parsed.month == month && parsed.day == day;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isEditing = widget.initialItem != null;
    return AlertDialog(
      title: Text(isEditing ? 'Editar producto' : 'Nuevo producto'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('inventory_name_field'),
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Nombre'),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('inventory_brand_field'),
                controller: _brandController,
                decoration: const InputDecoration(
                  labelText: 'Marca (opcional)',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('inventory_quantity_field'),
                      controller: _quantityController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Cantidad'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: const Key('inventory_unit_dropdown'),
                      initialValue: _selectedUnit,
                      decoration: const InputDecoration(labelText: 'Unidad'),
                      items: [
                        for (final unit in _unitOptions)
                          DropdownMenuItem(value: unit, child: Text(unit)),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _selectedUnit = value);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const Key('inventory_category_dropdown'),
                initialValue: _selectedCategory,
                decoration: const InputDecoration(labelText: 'Categoría'),
                items: [
                  for (final category in widget.categoryNames)
                    DropdownMenuItem(value: category, child: Text(category)),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _selectedCategory = value);
                  }
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('inventory_min_stock_field'),
                      controller: _minStockController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Stock mínimo',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const Key('inventory_expiry_field'),
                      controller: _expiryController,
                      decoration: const InputDecoration(
                        labelText: 'Vencimiento',
                        hintText: 'AAAA-MM-DD',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('inventory_location_field'),
                controller: _locationController,
                decoration: const InputDecoration(
                  labelText: 'Ubicación (opcional)',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const Key('inventory_form_error'),
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: colors.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('save_inventory_item_button'),
          onPressed: _saving ? null : _submit,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _InventoryItemCard extends StatelessWidget {
  const _InventoryItemCard({
    super.key,
    required this.item,
    required this.status,
    required this.onSendToShopping,
    required this.onEdit,
    required this.onDelete,
  });

  final InventoryItemModel item;
  final InventoryStatus status;
  final VoidCallback onSendToShopping;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final (badgeBg, badgeFg) = switch (status) {
      InventoryStatus.out => (colors.errorContainer, colors.onErrorContainer),
      InventoryStatus.expiring => (
        colors.surfaceContainerHigh,
        colors.onSurface,
      ),
      InventoryStatus.low => (colors.primaryContainer, colors.onPrimaryContainer),
      InventoryStatus.ok => (colors.surfaceContainer, colors.onSurfaceVariant),
    };

    final brand = item.brand?.trim();
    final subtitleParts = <String>[
      if (brand != null && brand.isNotEmpty) brand,
      if (item.categoryName != null && item.categoryName!.trim().isNotEmpty)
        item.categoryName!.trim(),
    ];

    return Card(
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitleParts.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    '${_formatQuantity(item.currentQuantity)} ${item.unit} · Mín: ${_formatQuantity(item.minimumThreshold)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    status.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: badgeFg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: Key('inventory_send_shopping_${item.id}'),
                      tooltip: 'Agregar a compras',
                      onPressed: onSendToShopping,
                      icon: const Icon(
                        Icons.add_shopping_cart_outlined,
                        size: 18,
                      ),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      padding: EdgeInsets.zero,
                    ),
                    IconButton(
                      key: Key('inventory_edit_${item.id}'),
                      tooltip: 'Editar producto',
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      padding: EdgeInsets.zero,
                    ),
                    IconButton(
                      key: Key('inventory_delete_${item.id}'),
                      tooltip: 'Eliminar producto',
                      onPressed: onDelete,
                      icon: Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: colors.error,
                      ),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _formatQuantity(double value) {
    if (value == value.roundToDouble()) {
      return '${value.toInt()}';
    }
    return value.toStringAsFixed(2);
  }
}
