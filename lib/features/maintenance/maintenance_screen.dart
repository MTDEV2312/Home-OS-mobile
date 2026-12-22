import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_controller.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_gateway.dart';
import 'package:material_ui/material_ui.dart';

/// Screen displaying household maintenance assets and service status metrics.
class MaintenanceScreen extends ConsumerStatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  ConsumerState<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends ConsumerState<MaintenanceScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(maintenanceControllerProvider);
      if (!state.isLoading) {
        ref.read(maintenanceControllerProvider.notifier).refresh();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(maintenanceControllerProvider);
    final controller = ref.read(maintenanceControllerProvider.notifier);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      key: const Key('maintenance_screen'),
      appBar: AppBar(
        title: const Text('Mantenimiento'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
        actions: [
          IconButton(
            key: const Key('maintenance_refresh_button'),
            tooltip: 'Actualizar',
            onPressed: () => controller.refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('new_asset_button'),
        tooltip: 'Agregar activo',
        onPressed: () => _showCreateAssetDialog(context),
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
                        key: const Key('maintenance_offline_banner'),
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
                        key: const Key('maintenance_pending_sync_banner'),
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
                            key: const Key('maintenance_stat_total'),
                            label: 'Total',
                            value: '${state.totalCount}',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _StatCard(
                            key: const Key('maintenance_stat_upcoming'),
                            label: 'Próximos',
                            value: '${state.upcomingCount}',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _StatCard(
                            key: const Key('maintenance_stat_overdue'),
                            label: 'Atrasados',
                            value: '${state.overdueCount}',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (state.assets.isEmpty)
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
                            'No hay activos registrados.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    else
                      for (final asset in state.assets) ...[
                        _AssetCard(
                          key: Key('maintenance_asset_${asset.id}'),
                          asset: asset,
                          summary: state.summaryFor(asset),
                          onDelete: () => _confirmDeleteAsset(context, asset),
                        ),
                        const SizedBox(height: 8),
                      ],
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _showCreateAssetDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _AssetFormDialog(
        onSubmit: (input) =>
            ref.read(maintenanceControllerProvider.notifier).createAsset(input),
      ),
    );
  }

  Future<void> _confirmDeleteAsset(
    BuildContext context,
    AssetModel asset,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar activo'),
        content: Text(
          '¿Deseas eliminar "${asset.name}" y todo su historial?',
        ),
        actions: [
          TextButton(
            key: const Key('cancel_delete_asset_button'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirm_delete_asset_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(maintenanceControllerProvider.notifier).deleteAsset(asset);
    }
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

class _AssetCard extends StatelessWidget {
  const _AssetCard({
    super.key,
    required this.asset,
    required this.summary,
    required this.onDelete,
  });

  final AssetModel asset;
  final AssetMaintenanceSummary summary;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final (badgeBg, badgeFg) = switch (summary.status) {
      MaintenanceStatus.overdue => (
        colors.errorContainer,
        colors.onErrorContainer,
      ),
      MaintenanceStatus.upcoming => (
        colors.surfaceContainerHigh,
        colors.onSurface,
      ),
      MaintenanceStatus.ok => (colors.surfaceContainer, colors.onSurfaceVariant),
    };

    final model = asset.modelNumber?.trim();
    final location = asset.location?.trim();
    final subtitleParts = <String>[
      asset.category.label,
      if (model != null && model.isNotEmpty) model,
      if (location != null && location.isNotEmpty) location,
    ];

    final lastText = summary.lastServiceDate ?? '—';
    final nextText = summary.nextServiceDate ?? '—';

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
                    asset.name,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitleParts.join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Último: $lastText · Próximo: $nextText',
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
                    summary.status.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: badgeFg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                IconButton(
                  key: Key('maintenance_delete_${asset.id}'),
                  tooltip: 'Eliminar activo',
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
      ),
    );
  }
}

class _AssetFormDialog extends StatefulWidget {
  const _AssetFormDialog({required this.onSubmit});

  final Future<void> Function(CreateAssetInput input) onSubmit;

  @override
  State<_AssetFormDialog> createState() => _AssetFormDialogState();
}

class _AssetFormDialogState extends State<_AssetFormDialog> {
  final _nameController = TextEditingController();
  final _brandController = TextEditingController();
  final _modelController = TextEditingController();
  final _serialController = TextEditingController();
  final _locationController = TextEditingController();
  final _purchaseDateController = TextEditingController();
  final _warrantyDateController = TextEditingController();

  AssetCategory _selectedCategory = AssetCategory.appliance;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _brandController.dispose();
    _modelController.dispose();
    _serialController.dispose();
    _locationController.dispose();
    _purchaseDateController.dispose();
    _warrantyDateController.dispose();
    super.dispose();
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

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'El nombre del activo es obligatorio');
      return;
    }

    final purchaseDate = _purchaseDateController.text.trim();
    if (purchaseDate.isNotEmpty && !_isValidIsoDate(purchaseDate)) {
      setState(
        () => _error = 'La fecha de compra debe usar formato AAAA-MM-DD',
      );
      return;
    }

    final warrantyDate = _warrantyDateController.text.trim();
    if (warrantyDate.isNotEmpty && !_isValidIsoDate(warrantyDate)) {
      setState(
        () => _error = 'La fecha de garantía debe usar formato AAAA-MM-DD',
      );
      return;
    }

    final combinedModel = [
      _brandController.text.trim(),
      _modelController.text.trim(),
    ].where((part) => part.isNotEmpty).join(' ');

    setState(() {
      _error = null;
      _saving = true;
    });

    try {
      await widget.onSubmit(
        CreateAssetInput(
          name: name,
          category: _selectedCategory,
          modelNumber: combinedModel.isEmpty ? null : combinedModel,
          serialNumber: _serialController.text.trim(),
          location: _locationController.text.trim(),
          purchaseDate: purchaseDate.isEmpty ? null : purchaseDate,
          warrantyExpiry: warrantyDate.isEmpty ? null : warrantyDate,
        ),
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on MaintenanceFailure catch (failure) {
      if (mounted) {
        setState(() {
          _error = failure.message;
          _saving = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'No se pudo guardar el activo';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Agregar activo'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('asset_name_field'),
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Nombre del activo',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<AssetCategory>(
                key: const Key('asset_category_dropdown'),
                initialValue: _selectedCategory,
                decoration: const InputDecoration(labelText: 'Categoría'),
                items: [
                  for (final category in AssetCategory.values)
                    DropdownMenuItem(
                      value: category,
                      child: Text(category.label),
                    ),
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
                      key: const Key('asset_brand_field'),
                      controller: _brandController,
                      decoration: const InputDecoration(
                        labelText: 'Marca (opcional)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const Key('asset_model_field'),
                      controller: _modelController,
                      decoration: const InputDecoration(
                        labelText: 'Modelo (opcional)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('asset_serial_field'),
                controller: _serialController,
                decoration: const InputDecoration(
                  labelText: 'Número de serie (opcional)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('asset_location_field'),
                controller: _locationController,
                decoration: const InputDecoration(
                  labelText: 'Ubicación (opcional)',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('asset_purchase_date_field'),
                      controller: _purchaseDateController,
                      decoration: const InputDecoration(
                        labelText: 'Compra',
                        hintText: 'AAAA-MM-DD',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const Key('asset_warranty_date_field'),
                      controller: _warrantyDateController,
                      decoration: const InputDecoration(
                        labelText: 'Garantía',
                        hintText: 'AAAA-MM-DD',
                      ),
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const Key('asset_form_error'),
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
          key: const Key('save_asset_button'),
          onPressed: _saving ? null : _submit,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
