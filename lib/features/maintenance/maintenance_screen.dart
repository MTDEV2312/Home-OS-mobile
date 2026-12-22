import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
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
                          onViewHistory: () => _showHistorySheet(context, asset),
                          onAddLog: () => _showLogDialog(context, asset.id),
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

  Future<void> _showLogDialog(
    BuildContext context,
    String assetId, {
    MaintenanceLogModel? initialLog,
  }) async {
    final user = ref.read(currentAuthUserProvider);
    final defaultPerformedBy = (user?.name?.trim().isNotEmpty == true)
        ? user!.name!.trim()
        : (user?.email.trim() ?? '');
    final now = ref.read(clockProvider)();
    final defaultServiceDate =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    await showDialog<void>(
      context: context,
      builder: (_) => _MaintenanceLogFormDialog(
        assetId: assetId,
        initialLog: initialLog,
        defaultPerformedBy: defaultPerformedBy,
        defaultServiceDate: defaultServiceDate,
        onSubmit: (input) => initialLog == null
            ? ref.read(maintenanceControllerProvider.notifier).createLog(input)
            : ref
                  .read(maintenanceControllerProvider.notifier)
                  .updateLog(initialLog, input),
      ),
    );
  }

  Future<void> _showHistorySheet(BuildContext context, AssetModel asset) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AssetHistorySheet(
        asset: asset,
        onAddLog: () => _showLogDialog(context, asset.id),
        onEditLog: (log) =>
            _showLogDialog(context, asset.id, initialLog: log),
        onDeleteLog: (log) => _confirmDeleteLog(context, log),
      ),
    );
  }

  Future<void> _confirmDeleteLog(
    BuildContext context,
    MaintenanceLogModel log,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar registro'),
        content: Text(
          '¿Deseas eliminar "${log.taskName}" del historial?',
        ),
        actions: [
          TextButton(
            key: const Key('cancel_delete_log_button'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirm_delete_log_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(maintenanceControllerProvider.notifier).deleteLog(log);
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
    required this.onViewHistory,
    required this.onAddLog,
    required this.onDelete,
  });

  final AssetModel asset;
  final AssetMaintenanceSummary summary;
  final VoidCallback onViewHistory;
  final VoidCallback onAddLog;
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
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: Key('maintenance_history_${asset.id}'),
                      tooltip: 'Ver historial',
                      onPressed: onViewHistory,
                      icon: const Icon(Icons.history, size: 18),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      padding: EdgeInsets.zero,
                    ),
                    IconButton(
                      key: Key('maintenance_add_log_${asset.id}'),
                      tooltip: 'Registrar mantenimiento',
                      onPressed: onAddLog,
                      icon: const Icon(Icons.add_task_outlined, size: 18),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      padding: EdgeInsets.zero,
                    ),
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

class _MaintenanceLogFormDialog extends StatefulWidget {
  const _MaintenanceLogFormDialog({
    required this.assetId,
    this.initialLog,
    required this.defaultPerformedBy,
    required this.defaultServiceDate,
    required this.onSubmit,
  });

  final String assetId;
  final MaintenanceLogModel? initialLog;
  final String defaultPerformedBy;
  final String defaultServiceDate;
  final Future<void> Function(CreateMaintenanceLogInput input) onSubmit;

  @override
  State<_MaintenanceLogFormDialog> createState() =>
      _MaintenanceLogFormDialogState();
}

class _MaintenanceLogFormDialogState extends State<_MaintenanceLogFormDialog> {
  late final TextEditingController _taskController;
  late final TextEditingController _performedByController;
  late final TextEditingController _costController;
  late final TextEditingController _serviceDateController;
  late final TextEditingController _nextServiceDateController;
  late final TextEditingController _notesController;

  String? _error;
  bool _saving = false;

  static String _formatCost(double? cost) {
    if (cost == null) return '';
    if (cost == cost.roundToDouble()) return '${cost.toInt()}';
    return cost.toString();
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
  void initState() {
    super.initState();
    final initial = widget.initialLog;
    _taskController = TextEditingController(text: initial?.taskName ?? '');
    _performedByController = TextEditingController(
      text: initial != null
          ? (initial.performedBy ?? '')
          : widget.defaultPerformedBy,
    );
    _costController = TextEditingController(text: _formatCost(initial?.cost));
    _serviceDateController = TextEditingController(
      text: initial?.serviceDate?.split('T').first ?? widget.defaultServiceDate,
    );
    _nextServiceDateController = TextEditingController(
      text: initial?.nextServiceDate?.split('T').first ?? '',
    );
    _notesController = TextEditingController(text: initial?.notes ?? '');
  }

  @override
  void dispose() {
    _taskController.dispose();
    _performedByController.dispose();
    _costController.dispose();
    _serviceDateController.dispose();
    _nextServiceDateController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _applyShortcut(int months) {
    final base = _serviceDateController.text.trim().isNotEmpty
        ? _serviceDateController.text.trim()
        : widget.defaultServiceDate;
    final suggested = addMonthsToIsoDate(base, months);
    if (suggested.isNotEmpty) {
      setState(() {
        _nextServiceDateController.text = suggested;
      });
    }
  }

  Future<void> _submit() async {
    final taskName = _taskController.text.trim();
    if (taskName.isEmpty) {
      setState(() => _error = 'La tarea realizada es obligatoria');
      return;
    }

    final costRaw = _costController.text.trim().replaceAll(',', '.');
    double? parsedCost;
    if (costRaw.isNotEmpty) {
      parsedCost = double.tryParse(costRaw);
      if (parsedCost == null || parsedCost < 0) {
        setState(() => _error = 'El costo debe ser mayor o igual a 0');
        return;
      }
    }

    final serviceDate = _serviceDateController.text.trim();
    if (serviceDate.isNotEmpty && !_isValidIsoDate(serviceDate)) {
      setState(
        () => _error = 'La fecha del servicio debe usar formato AAAA-MM-DD',
      );
      return;
    }

    final nextServiceDate = _nextServiceDateController.text.trim();
    if (nextServiceDate.isNotEmpty && !_isValidIsoDate(nextServiceDate)) {
      setState(
        () => _error =
            'La fecha de próximo mantenimiento debe usar formato AAAA-MM-DD',
      );
      return;
    }

    setState(() {
      _error = null;
      _saving = true;
    });

    try {
      await widget.onSubmit(
        CreateMaintenanceLogInput(
          assetId: widget.assetId,
          taskName: taskName,
          performedBy: _performedByController.text.trim(),
          serviceDate: serviceDate.isEmpty ? null : serviceDate,
          cost: parsedCost,
          nextServiceDate: nextServiceDate.isEmpty ? null : nextServiceDate,
          notes: _notesController.text.trim(),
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
          _error = 'No se pudo guardar el registro';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isEditing = widget.initialLog != null;
    return AlertDialog(
      title: Text(
        isEditing ? 'Editar mantenimiento' : 'Registrar mantenimiento',
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('log_task_field'),
                controller: _taskController,
                decoration: const InputDecoration(labelText: 'Tarea realizada'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('log_performed_by_field'),
                      controller: _performedByController,
                      decoration: const InputDecoration(
                        labelText: 'Realizado por',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const Key('log_cost_field'),
                      controller: _costController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Costo'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('log_service_date_field'),
                controller: _serviceDateController,
                decoration: const InputDecoration(
                  labelText: 'Fecha del servicio',
                  hintText: 'AAAA-MM-DD',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('log_next_service_date_field'),
                controller: _nextServiceDateController,
                decoration: const InputDecoration(
                  labelText: 'Próximo mantenimiento (opcional)',
                  hintText: 'AAAA-MM-DD',
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  ActionChip(
                    key: const Key('log_suggest_3m'),
                    label: const Text('+3 meses'),
                    onPressed: () => _applyShortcut(3),
                  ),
                  ActionChip(
                    key: const Key('log_suggest_6m'),
                    label: const Text('+6 meses'),
                    onPressed: () => _applyShortcut(6),
                  ),
                  ActionChip(
                    key: const Key('log_suggest_12m'),
                    label: const Text('+1 año'),
                    onPressed: () => _applyShortcut(12),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('log_notes_field'),
                controller: _notesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notas (opcional)',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const Key('log_form_error'),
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
          key: const Key('save_log_button'),
          onPressed: _saving ? null : _submit,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _AssetHistorySheet extends ConsumerWidget {
  const _AssetHistorySheet({
    required this.asset,
    required this.onAddLog,
    required this.onEditLog,
    required this.onDeleteLog,
  });

  final AssetModel asset;
  final VoidCallback onAddLog;
  final ValueChanged<MaintenanceLogModel> onEditLog;
  final ValueChanged<MaintenanceLogModel> onDeleteLog;

  static String _formatCost(double? cost) {
    if (cost == null) return '\$ 0';
    if (cost == cost.roundToDouble()) return '\$ ${cost.toInt()}';
    return '\$ ${cost.toStringAsFixed(2)}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(maintenanceControllerProvider);
    final logs = List<MaintenanceLogModel>.of(state.logsForAsset(asset.id))
      ..sort((a, b) {
        final dateA = a.serviceDate?.split('T').first ?? '';
        final dateB = b.serviceDate?.split('T').first ?? '';
        final byService = dateB.compareTo(dateA);
        if (byService != 0) return byService;
        final createdA = a.createdAt?.toIso8601String() ?? '';
        final createdB = b.createdAt?.toIso8601String() ?? '';
        return createdB.compareTo(createdA);
      });
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SafeArea(
      key: const Key('maintenance_history_sheet'),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.78,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Historial de mantenimiento',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          asset.name,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('close_history_sheet_button'),
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    logs.length == 1
                        ? '1 registro'
                        : '${logs.length} registros',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('history_add_log_button'),
                    onPressed: onAddLog,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Registrar'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (logs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No hay registros de mantenimiento para este activo.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: logs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final log = logs[index];
                      final serviceText =
                          log.serviceDate?.split('T').first ?? '—';
                      final nextText =
                          log.nextServiceDate?.split('T').first ?? '—';
                      final performedBy = log.performedBy?.trim();
                      final notes = log.notes?.trim();

                      return Card(
                        key: Key('maintenance_log_${log.id}'),
                        elevation: 0,
                        color: colors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      log.taskName,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      [
                                        if (performedBy != null &&
                                            performedBy.isNotEmpty)
                                          performedBy,
                                        _formatCost(log.cost),
                                      ].join(' · '),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Servicio: $serviceText · Próximo: $nextText',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                    if (notes != null && notes.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        notes,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    key: Key('maintenance_log_edit_${log.id}'),
                                    tooltip: 'Editar registro',
                                    onPressed: () => onEditLog(log),
                                    icon: const Icon(
                                      Icons.edit_outlined,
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
                                    key: Key(
                                      'maintenance_log_delete_${log.id}',
                                    ),
                                    tooltip: 'Eliminar registro',
                                    onPressed: () => onDeleteLog(log),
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
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
