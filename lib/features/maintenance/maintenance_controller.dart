import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_gateway.dart';

/// State of household maintenance assets, logs, and offline sync status.
class MaintenanceState {
  const MaintenanceState({
    this.assets = const [],
    this.logs = const [],
    required this.referenceDate,
    this.isLoading = false,
    this.isOffline = false,
    this.pendingSyncCount = 0,
  });

  final List<AssetModel> assets;
  final List<MaintenanceLogModel> logs;
  final DateTime referenceDate;
  final bool isLoading;
  final bool isOffline;
  final int pendingSyncCount;

  List<MaintenanceLogModel> logsForAsset(String assetId) =>
      logs.where((log) => log.assetId == assetId).toList();

  AssetMaintenanceSummary summaryFor(AssetModel asset) =>
      computeAssetMaintenanceSummary(
        assetLogs: logsForAsset(asset.id),
        referenceDate: referenceDate,
      );

  int get totalCount => assets.length;

  int get upcomingCount => assets
      .where((asset) => summaryFor(asset).status == MaintenanceStatus.upcoming)
      .length;

  int get overdueCount => assets
      .where((asset) => summaryFor(asset).status == MaintenanceStatus.overdue)
      .length;

  MaintenanceState copyWith({
    List<AssetModel>? assets,
    List<MaintenanceLogModel>? logs,
    DateTime? referenceDate,
    bool? isLoading,
    bool? isOffline,
    int? pendingSyncCount,
  }) {
    return MaintenanceState(
      assets: assets ?? this.assets,
      logs: logs ?? this.logs,
      referenceDate: referenceDate ?? this.referenceDate,
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
      pendingSyncCount: pendingSyncCount ?? this.pendingSyncCount,
    );
  }
}

/// Loads and caches maintenance assets and logs for the active household.
class MaintenanceController extends Notifier<MaintenanceState> {
  bool _disposed = false;
  bool _isSyncing = false;
  int _localIdSeq = 0;

  static const _syncEntityTypes = ['maintenance_asset', 'maintenance_log'];

  @override
  MaintenanceState build() {
    final now = ref.watch(clockProvider)();
    final householdId = ref.watch(
      householdControllerProvider.select(
        (s) => s.activeHousehold?.household.id,
      ),
    );
    _disposed = false;

    StreamSubscription<bool>? connectivitySub;
    if (householdId != null) {
      connectivitySub = ref
          .read(connectivityMonitorProvider)
          .onStatusChange
          .listen((online) {
            if (online && !_disposed) {
              unawaited(syncPendingOperations(householdId));
            }
          });
    }

    ref.onDispose(() {
      _disposed = true;
      connectivitySub?.cancel();
    });

    if (householdId == null) {
      return MaintenanceState(referenceDate: now);
    }

    Future.microtask(() => _load(householdId));
    return MaintenanceState(referenceDate: now, isLoading: true);
  }

  /// Refreshes maintenance assets and logs from backend or local cache.
  Future<void> refresh() async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) return;
    await _load(householdId);
  }

  /// Creates a new maintenance asset online and updates state and local cache.
  Future<void> createAsset(CreateAssetInput input) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const MaintenanceFailure('No hay un hogar activo');
    }

    final trimmedName = input.name.trim();
    if (trimmedName.isEmpty) {
      throw const MaintenanceFailure('El nombre del activo es obligatorio');
    }
    final normalizedPurchaseDate = _normalizeIsoDate(
      input.purchaseDate,
      fieldError: 'La fecha de compra debe usar formato AAAA-MM-DD',
    );
    final normalizedWarrantyDate = _normalizeIsoDate(
      input.warrantyExpiry,
      fieldError: 'La fecha de garantía debe usar formato AAAA-MM-DD',
    );

    final normalizedInput = CreateAssetInput(
      name: trimmedName,
      category: input.category,
      modelNumber: _nullIfEmpty(input.modelNumber),
      serialNumber: _nullIfEmpty(input.serialNumber),
      purchaseDate: normalizedPurchaseDate,
      warrantyExpiry: normalizedWarrantyDate,
      location: _nullIfEmpty(input.location),
      createdBy: input.createdBy ?? ref.read(currentAuthUserProvider)?.id,
    );

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final now = ref.read(clockProvider)();
      final localId =
          'local-asset-${now.microsecondsSinceEpoch}-${++_localIdSeq}';
      final localAsset = AssetModel(
        id: localId,
        householdId: householdId,
        name: normalizedInput.name,
        category: normalizedInput.category,
        modelNumber: normalizedInput.modelNumber,
        serialNumber: normalizedInput.serialNumber,
        purchaseDate: normalizedInput.purchaseDate,
        warrantyExpiry: normalizedInput.warrantyExpiry,
        location: normalizedInput.location,
        createdBy: normalizedInput.createdBy,
        createdAt: now,
        updatedAt: now,
      );
      if (db != null) {
        await db.upsertAsset(_assetToCompanion(householdId, localAsset));
        await db.enqueueSyncOperation(
          PendingSyncOperationsCompanion.insert(
            householdId: householdId,
            entityType: 'maintenance_asset',
            entityId: localId,
            operation: 'CREATE',
            payload: jsonEncode({
              'name': normalizedInput.name,
              'category': normalizedInput.category.dbValue,
              'model_number': normalizedInput.modelNumber,
              'serial_number': normalizedInput.serialNumber,
              'purchase_date': normalizedInput.purchaseDate,
              'warranty_expiry': normalizedInput.warrantyExpiry,
              'location': normalizedInput.location,
              'created_by': normalizedInput.createdBy,
            }),
          ),
        );
      }
      final pendingCount = db != null
          ? (await db.getPendingSyncOperations(
              householdId,
              entityTypes: _syncEntityTypes,
            )).length
          : state.pendingSyncCount + 1;
      if (_disposed) return;

      final updatedAssets = [...state.assets, localAsset]
        ..sort((a, b) => a.name.compareTo(b.name));
      state = state.copyWith(
        assets: updatedAssets,
        isOffline: true,
        pendingSyncCount: pendingCount,
      );
      return;
    }

    final created = await ref
        .read(maintenanceGatewayProvider)
        .createAsset(householdId: householdId, input: normalizedInput);
    if (db != null) {
      await db.upsertAsset(_assetToCompanion(householdId, created));
    }
    if (_disposed) return;

    final updatedAssets = [
      for (final existing in state.assets)
        if (existing.id != created.id) existing,
      created,
    ]..sort((a, b) => a.name.compareTo(b.name));

    state = state.copyWith(assets: updatedAssets, isOffline: false);
  }

  /// Deletes a maintenance asset online or queues offline (canceling local ops).
  Future<void> deleteAsset(AssetModel asset) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const MaintenanceFailure('No hay un hogar activo');
    }

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      if (db != null) {
        if (asset.id.startsWith('local-asset-')) {
          await db.deletePendingSyncOperationsForAsset(
            householdId: householdId,
            assetId: asset.id,
          );
          await db.deleteAsset(householdId: householdId, assetId: asset.id);
        } else {
          await db.deleteAsset(householdId: householdId, assetId: asset.id);
          await db.enqueueSyncOperation(
            PendingSyncOperationsCompanion.insert(
              householdId: householdId,
              entityType: 'maintenance_asset',
              entityId: asset.id,
              operation: 'DELETE',
              payload: '{}',
            ),
          );
        }
      }
      final pendingCount = db != null
          ? (await db.getPendingSyncOperations(
              householdId,
              entityTypes: _syncEntityTypes,
            )).length
          : (asset.id.startsWith('local-asset-')
                ? state.pendingSyncCount
                : state.pendingSyncCount + 1);
      if (_disposed) return;

      state = state.copyWith(
        assets: [
          for (final existing in state.assets)
            if (existing.id != asset.id) existing,
        ],
        logs: [
          for (final log in state.logs)
            if (log.assetId != asset.id) log,
        ],
        isOffline: true,
        pendingSyncCount: pendingCount,
      );
      return;
    }

    await ref
        .read(maintenanceGatewayProvider)
        .deleteAsset(householdId: householdId, assetId: asset.id);
    if (db != null) {
      await db.deleteAsset(householdId: householdId, assetId: asset.id);
    }
    if (_disposed) return;

    state = state.copyWith(
      assets: [
        for (final existing in state.assets)
          if (existing.id != asset.id) existing,
      ],
      logs: [
        for (final log in state.logs)
          if (log.assetId != asset.id) log,
      ],
      isOffline: false,
    );
  }

  /// Creates a maintenance log online and updates state and local cache.
  Future<void> createLog(CreateMaintenanceLogInput input) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const MaintenanceFailure('No hay un hogar activo');
    }

    final trimmedTask = input.taskName.trim();
    if (trimmedTask.isEmpty) {
      throw const MaintenanceFailure('La tarea realizada es obligatoria');
    }
    final cost = input.cost ?? 0.0;
    if (cost.isNaN || cost < 0) {
      throw const MaintenanceFailure('El costo debe ser mayor o igual a 0');
    }

    final today = ref.read(clockProvider)();
    final todayIso =
        '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final normalizedServiceDate =
        _normalizeIsoDate(
          input.serviceDate,
          fieldError: 'La fecha del servicio debe usar formato AAAA-MM-DD',
        ) ??
        todayIso;
    final normalizedNextDate = _normalizeIsoDate(
      input.nextServiceDate,
      fieldError:
          'La fecha de próximo mantenimiento debe usar formato AAAA-MM-DD',
    );
    final authUser = ref.read(currentAuthUserProvider);
    final defaultPerformedBy =
        _nullIfEmpty(authUser?.name) ?? _nullIfEmpty(authUser?.email) ?? 'Miembro';
    final normalizedInput = CreateMaintenanceLogInput(
      assetId: input.assetId,
      taskName: trimmedTask,
      performedBy: _nullIfEmpty(input.performedBy) ?? defaultPerformedBy,
      serviceDate: normalizedServiceDate,
      cost: cost,
      notes: _nullIfEmpty(input.notes),
      nextServiceDate: normalizedNextDate,
      createdBy: input.createdBy ?? authUser?.id,
    );

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final localId =
          'local-log-${today.microsecondsSinceEpoch}-${++_localIdSeq}';
      final localLog = MaintenanceLogModel(
        id: localId,
        assetId: normalizedInput.assetId,
        householdId: householdId,
        taskName: normalizedInput.taskName,
        performedBy: normalizedInput.performedBy,
        serviceDate: normalizedInput.serviceDate,
        cost: normalizedInput.cost,
        notes: normalizedInput.notes,
        nextServiceDate: normalizedInput.nextServiceDate,
        createdBy: normalizedInput.createdBy,
        createdAt: today,
      );
      if (db != null) {
        await db.upsertMaintenanceLog(_logToCompanion(householdId, localLog));
        await db.enqueueSyncOperation(
          PendingSyncOperationsCompanion.insert(
            householdId: householdId,
            entityType: 'maintenance_log',
            entityId: localId,
            operation: 'CREATE',
            payload: jsonEncode({
              'asset_id': normalizedInput.assetId,
              'task_name': normalizedInput.taskName,
              'performed_by': normalizedInput.performedBy,
              'service_date': normalizedInput.serviceDate,
              'cost': normalizedInput.cost,
              'notes': normalizedInput.notes,
              'next_service_date': normalizedInput.nextServiceDate,
              'created_by': normalizedInput.createdBy,
            }),
          ),
        );
      }
      final pendingCount = db != null
          ? (await db.getPendingSyncOperations(
              householdId,
              entityTypes: _syncEntityTypes,
            )).length
          : state.pendingSyncCount + 1;
      if (_disposed) return;

      final updatedLogs = [...state.logs, localLog]..sort(_compareLogsDesc);
      state = state.copyWith(
        logs: updatedLogs,
        isOffline: true,
        pendingSyncCount: pendingCount,
      );
      return;
    }

    final created = await ref
        .read(maintenanceGatewayProvider)
        .createMaintenanceLog(
          householdId: householdId,
          input: normalizedInput,
        );
    if (db != null) {
      await db.upsertMaintenanceLog(_logToCompanion(householdId, created));
    }
    if (_disposed) return;

    final updatedLogs = [
      for (final log in state.logs)
        if (log.id != created.id) log,
      created,
    ]..sort(_compareLogsDesc);

    state = state.copyWith(logs: updatedLogs, isOffline: false);
  }

  /// Updates an existing maintenance log online and updates state and cache.
  Future<void> updateLog(
    MaintenanceLogModel existing,
    CreateMaintenanceLogInput input,
  ) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const MaintenanceFailure('No hay un hogar activo');
    }

    final trimmedTask = input.taskName.trim();
    if (trimmedTask.isEmpty) {
      throw const MaintenanceFailure('La tarea realizada es obligatoria');
    }
    final cost = input.cost ?? 0.0;
    if (cost.isNaN || cost < 0) {
      throw const MaintenanceFailure('El costo debe ser mayor o igual a 0');
    }

    final normalizedServiceDate = _normalizeIsoDate(
      input.serviceDate,
      fieldError: 'La fecha del servicio debe usar formato AAAA-MM-DD',
    );
    final normalizedNextDate = _normalizeIsoDate(
      input.nextServiceDate,
      fieldError:
          'La fecha de próximo mantenimiento debe usar formato AAAA-MM-DD',
    );
    final normalizedInput = CreateMaintenanceLogInput(
      assetId: existing.assetId,
      taskName: trimmedTask,
      performedBy: _nullIfEmpty(input.performedBy),
      serviceDate: normalizedServiceDate,
      cost: cost,
      notes: _nullIfEmpty(input.notes),
      nextServiceDate: normalizedNextDate,
      createdBy: existing.createdBy,
    );

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final updatedLog = existing.copyWith(
        taskName: normalizedInput.taskName,
        performedBy: normalizedInput.performedBy,
        serviceDate: normalizedInput.serviceDate,
        cost: normalizedInput.cost,
        notes: normalizedInput.notes,
        nextServiceDate: normalizedInput.nextServiceDate,
      );
      if (db != null) {
        await db.upsertMaintenanceLog(_logToCompanion(householdId, updatedLog));
        await db.enqueueSyncOperation(
          PendingSyncOperationsCompanion.insert(
            householdId: householdId,
            entityType: 'maintenance_log',
            entityId: existing.id,
            operation: 'UPDATE',
            payload: jsonEncode({
              'asset_id': existing.assetId,
              'task_name': normalizedInput.taskName,
              'performed_by': normalizedInput.performedBy,
              'service_date': normalizedInput.serviceDate,
              'cost': normalizedInput.cost,
              'notes': normalizedInput.notes,
              'next_service_date': normalizedInput.nextServiceDate,
            }),
          ),
        );
      }
      final pendingCount = db != null
          ? (await db.getPendingSyncOperations(
              householdId,
              entityTypes: _syncEntityTypes,
            )).length
          : state.pendingSyncCount + 1;
      if (_disposed) return;

      final updatedLogs = [
        for (final log in state.logs)
          if (log.id == updatedLog.id) updatedLog else log,
      ]..sort(_compareLogsDesc);
      state = state.copyWith(
        logs: updatedLogs,
        isOffline: true,
        pendingSyncCount: pendingCount,
      );
      return;
    }

    final updated = await ref
        .read(maintenanceGatewayProvider)
        .updateMaintenanceLog(
          householdId: householdId,
          logId: existing.id,
          input: normalizedInput,
        );
    if (db != null) {
      await db.upsertMaintenanceLog(_logToCompanion(householdId, updated));
    }
    if (_disposed) return;

    final updatedLogs = [
      for (final log in state.logs)
        if (log.id == updated.id) updated else log,
    ]..sort(_compareLogsDesc);

    state = state.copyWith(logs: updatedLogs, isOffline: false);
  }

  /// Deletes a maintenance log online or queues offline (canceling local ops).
  Future<void> deleteLog(MaintenanceLogModel log) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const MaintenanceFailure('No hay un hogar activo');
    }

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      if (db != null) {
        await db.deleteMaintenanceLog(householdId: householdId, logId: log.id);
        if (log.id.startsWith('local-log-')) {
          await db.deletePendingSyncOperationsForEntity(
            householdId: householdId,
            entityType: 'maintenance_log',
            entityId: log.id,
          );
        } else {
          await db.enqueueSyncOperation(
            PendingSyncOperationsCompanion.insert(
              householdId: householdId,
              entityType: 'maintenance_log',
              entityId: log.id,
              operation: 'DELETE',
              payload: '{}',
            ),
          );
        }
      }
      final pendingCount = db != null
          ? (await db.getPendingSyncOperations(
              householdId,
              entityTypes: _syncEntityTypes,
            )).length
          : (log.id.startsWith('local-log-')
                ? state.pendingSyncCount
                : state.pendingSyncCount + 1);
      if (_disposed) return;

      state = state.copyWith(
        logs: [
          for (final existing in state.logs)
            if (existing.id != log.id) existing,
        ],
        isOffline: true,
        pendingSyncCount: pendingCount,
      );
      return;
    }

    await ref
        .read(maintenanceGatewayProvider)
        .deleteMaintenanceLog(householdId: householdId, logId: log.id);
    if (db != null) {
      await db.deleteMaintenanceLog(householdId: householdId, logId: log.id);
    }
    if (_disposed) return;

    state = state.copyWith(
      logs: [
        for (final existing in state.logs)
          if (existing.id != log.id) existing,
      ],
      isOffline: false,
    );
  }

  static int _compareLogsDesc(MaintenanceLogModel a, MaintenanceLogModel b) {
    final dateA = a.serviceDate?.split('T').first ?? '';
    final dateB = b.serviceDate?.split('T').first ?? '';
    final byService = dateB.compareTo(dateA);
    if (byService != 0) return byService;
    final createdA = a.createdAt?.toIso8601String() ?? '';
    final createdB = b.createdAt?.toIso8601String() ?? '';
    return createdB.compareTo(createdA);
  }

  static String? _nullIfEmpty(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _normalizeIsoDate(String? raw, {required String fieldError}) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final datePart = trimmed.split('T').first;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(datePart);
    if (match == null) {
      throw MaintenanceFailure(fieldError);
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      throw MaintenanceFailure(fieldError);
    }
    return datePart;
  }

  /// Flushes queued offline maintenance operations in FIFO order when online.
  Future<void> syncPendingOperations(String householdId) async {
    if (_isSyncing || _disposed) return;
    _isSyncing = true;
    try {
      final db = ref.read(appDatabaseProvider);
      final online = await ref.read(connectivityMonitorProvider).isOnline();
      if (db == null || !online || _disposed) return;

      final gateway = ref.read(maintenanceGatewayProvider);

      while (!_disposed) {
        final ops = await db.getPendingSyncOperations(
          householdId,
          entityTypes: _syncEntityTypes,
        );
        if (ops.isEmpty) break;
        final op = ops.first;

        try {
          final payload = Map<String, dynamic>.from(
            jsonDecode(op.payload) as Map,
          );
          if (op.entityType == 'maintenance_asset' &&
              op.operation == 'CREATE') {
            final created = await gateway.createAsset(
              householdId: householdId,
              input: CreateAssetInput(
                name: (payload['name'] ?? '') as String,
                category: AssetCategory.fromDbValue(
                  payload['category'] as String?,
                ),
                modelNumber: payload['model_number'] as String?,
                serialNumber: payload['serial_number'] as String?,
                purchaseDate: payload['purchase_date'] as String?,
                warrantyExpiry: payload['warranty_expiry'] as String?,
                location: payload['location'] as String?,
                createdBy:
                    (payload['created_by'] as String?) ??
                    ref.read(currentAuthUserProvider)?.id,
              ),
            );
            await db.replaceAssetId(
              householdId: householdId,
              localAssetId: op.entityId,
              syncedAsset: _assetToCompanion(householdId, created),
            );
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'maintenance_asset' &&
              op.operation == 'DELETE') {
            await gateway.deleteAsset(
              householdId: householdId,
              assetId: op.entityId,
            );
            await db.deleteAsset(
              householdId: householdId,
              assetId: op.entityId,
            );
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'maintenance_log' &&
              op.operation == 'CREATE') {
            final assetId = (payload['asset_id'] ?? '') as String;
            if (assetId.isEmpty) break;
            final created = await gateway.createMaintenanceLog(
              householdId: householdId,
              input: CreateMaintenanceLogInput(
                assetId: assetId,
                taskName: (payload['task_name'] ?? '') as String,
                performedBy: payload['performed_by'] as String?,
                serviceDate: payload['service_date'] as String?,
                cost: (payload['cost'] as num?)?.toDouble(),
                notes: payload['notes'] as String?,
                nextServiceDate: payload['next_service_date'] as String?,
                createdBy:
                    (payload['created_by'] as String?) ??
                    ref.read(currentAuthUserProvider)?.id,
              ),
            );
            await db.replaceMaintenanceLogId(
              localId: op.entityId,
              syncedLog: _logToCompanion(householdId, created),
            );
            await db.remapPendingSyncEntityId(
              householdId: householdId,
              entityType: 'maintenance_log',
              fromEntityId: op.entityId,
              toEntityId: created.id,
            );
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'maintenance_log' &&
              op.operation == 'UPDATE') {
            final updated = await gateway.updateMaintenanceLog(
              householdId: householdId,
              logId: op.entityId,
              input: CreateMaintenanceLogInput(
                assetId: (payload['asset_id'] ?? '') as String,
                taskName: (payload['task_name'] ?? '') as String,
                performedBy: payload['performed_by'] as String?,
                serviceDate: payload['service_date'] as String?,
                cost: (payload['cost'] as num?)?.toDouble(),
                notes: payload['notes'] as String?,
                nextServiceDate: payload['next_service_date'] as String?,
              ),
            );
            await db.upsertMaintenanceLog(_logToCompanion(householdId, updated));
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'maintenance_log' &&
              op.operation == 'DELETE') {
            await gateway.deleteMaintenanceLog(
              householdId: householdId,
              logId: op.entityId,
            );
            await db.deleteMaintenanceLog(
              householdId: householdId,
              logId: op.entityId,
            );
            await db.deletePendingSyncOperation(op.id);
          } else {
            break;
          }
        } catch (_) {
          break;
        }
      }

      final remaining = (await db.getPendingSyncOperations(
        householdId,
        entityTypes: _syncEntityTypes,
      )).length;

      if (remaining == 0) {
        try {
          final remote = await gateway.getMaintenanceData(householdId);
          await db.replaceMaintenanceDataForHousehold(
            householdId: householdId,
            assets: [
              for (final asset in remote.assets)
                _assetToCompanion(householdId, asset),
            ],
            logs: [
              for (final log in remote.logs) _logToCompanion(householdId, log),
            ],
          );
          if (_disposed) return;

          final sortedAssets = List<AssetModel>.of(remote.assets)
            ..sort((a, b) => a.name.compareTo(b.name));

          state = state.copyWith(
            assets: sortedAssets,
            logs: remote.logs,
            isLoading: false,
            isOffline: false,
            pendingSyncCount: 0,
          );
        } catch (_) {
          if (_disposed) return;
          await _loadFromCache(db, householdId, offline: true);
        }
      } else {
        await _loadFromCache(db, householdId, offline: true);
      }
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _load(String householdId) async {
    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (_disposed) return;

    if (!online) {
      await _loadFromCache(db, householdId, offline: true);
      return;
    }

    if (db != null) {
      final pending = await db.getPendingSyncOperations(
        householdId,
        entityTypes: _syncEntityTypes,
      );
      if (pending.isNotEmpty) {
        await syncPendingOperations(householdId);
        return;
      }
    }

    try {
      final data = await ref
          .read(maintenanceGatewayProvider)
          .getMaintenanceData(householdId);
      if (_disposed) return;

      if (db != null) {
        await db.replaceMaintenanceDataForHousehold(
          householdId: householdId,
          assets: [
            for (final asset in data.assets)
              _assetToCompanion(householdId, asset),
          ],
          logs: [
            for (final log in data.logs) _logToCompanion(householdId, log),
          ],
        );
      }

      final pendingCount = db != null
          ? (await db.getPendingSyncOperations(
              householdId,
              entityTypes: _syncEntityTypes,
            )).length
          : 0;
      if (_disposed) return;

      final sortedAssets = List<AssetModel>.of(data.assets)
        ..sort((a, b) => a.name.compareTo(b.name));

      state = state.copyWith(
        assets: sortedAssets,
        logs: data.logs,
        isLoading: false,
        isOffline: false,
        pendingSyncCount: pendingCount,
      );
    } catch (_) {
      if (_disposed) return;
      await _loadFromCache(db, householdId, offline: true);
    }
  }

  Future<void> _loadFromCache(
    AppDatabase? db,
    String householdId, {
    required bool offline,
  }) async {
    if (db == null) {
      state = state.copyWith(isLoading: false, isOffline: offline);
      return;
    }
    final cachedAssets = await db.getAssetsForHousehold(householdId);
    final cachedLogs = await db.getMaintenanceLogsForHousehold(householdId);
    final pendingOps = await db.getPendingSyncOperations(
      householdId,
      entityTypes: _syncEntityTypes,
    );
    if (_disposed) return;

    state = state.copyWith(
      assets: [for (final row in cachedAssets) _cachedAssetToModel(row)],
      logs: [for (final row in cachedLogs) _cachedLogToModel(row)],
      isLoading: false,
      isOffline: offline,
      pendingSyncCount: pendingOps.length,
    );
  }

  static CachedAssetsCompanion _assetToCompanion(
    String householdId,
    AssetModel asset,
  ) {
    return CachedAssetsCompanion.insert(
      id: asset.id,
      householdId: householdId,
      name: asset.name,
      category: asset.category.dbValue,
      modelNumber: Value(asset.modelNumber),
      serialNumber: Value(asset.serialNumber),
      purchaseDate: Value(asset.purchaseDate),
      warrantyExpiry: Value(asset.warrantyExpiry),
      location: Value(asset.location),
      manualUrl: Value(asset.manualUrl),
      createdBy: Value(asset.createdBy),
      createdAt: Value(asset.createdAt),
      updatedAt: Value(asset.updatedAt),
    );
  }

  static CachedMaintenanceLogsCompanion _logToCompanion(
    String householdId,
    MaintenanceLogModel log,
  ) {
    return CachedMaintenanceLogsCompanion.insert(
      id: log.id,
      assetId: log.assetId,
      householdId: householdId,
      taskName: log.taskName,
      performedBy: Value(log.performedBy),
      serviceDate: Value(log.serviceDate),
      cost: Value(log.cost),
      notes: Value(log.notes),
      nextServiceDate: Value(log.nextServiceDate),
      createdBy: Value(log.createdBy),
      createdAt: Value(log.createdAt),
    );
  }

  static AssetModel _cachedAssetToModel(CachedAsset row) {
    return AssetModel(
      id: row.id,
      householdId: row.householdId,
      name: row.name,
      category: AssetCategory.fromDbValue(row.category),
      modelNumber: row.modelNumber,
      serialNumber: row.serialNumber,
      purchaseDate: row.purchaseDate,
      warrantyExpiry: row.warrantyExpiry,
      location: row.location,
      manualUrl: row.manualUrl,
      createdBy: row.createdBy,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }

  static MaintenanceLogModel _cachedLogToModel(CachedMaintenanceLog row) {
    return MaintenanceLogModel(
      id: row.id,
      assetId: row.assetId,
      householdId: row.householdId,
      taskName: row.taskName,
      performedBy: row.performedBy,
      serviceDate: row.serviceDate,
      cost: row.cost,
      notes: row.notes,
      nextServiceDate: row.nextServiceDate,
      createdBy: row.createdBy,
      createdAt: row.createdAt,
    );
  }
}

/// Provides the active household [MaintenanceState].
final maintenanceControllerProvider =
    NotifierProvider<MaintenanceController, MaintenanceState>(
      MaintenanceController.new,
    );
