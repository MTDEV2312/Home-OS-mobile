import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/inventory/inventory_gateway.dart';
import 'package:home_os_mobile/features/shopping/shopping_controller.dart';
import 'package:home_os_mobile/features/shopping/shopping_gateway.dart';

/// State of household inventory items, category filter, and offline status.
class InventoryState {
  const InventoryState({
    this.items = const [],
    this.categories = const [],
    this.selectedCategory = 'Todos',
    required this.referenceDate,
    this.isLoading = false,
    this.isOffline = false,
    this.pendingSyncCount = 0,
  });

  final List<InventoryItemModel> items;
  final List<InventoryCategoryModel> categories;
  final String selectedCategory;
  final DateTime referenceDate;
  final bool isLoading;
  final bool isOffline;
  final int pendingSyncCount;

  /// Filter chips starting with `'Todos'` followed by sorted unique categories.
  List<String> get availableCategories {
    final names = <String>{};
    for (final category in categories) {
      final trimmed = category.name.trim();
      if (trimmed.isNotEmpty) names.add(trimmed);
    }
    for (final item in items) {
      final trimmed = item.categoryName?.trim();
      if (trimmed != null && trimmed.isNotEmpty) names.add(trimmed);
    }
    final sorted = names.toList()..sort();
    return ['Todos', ...sorted];
  }

  /// Items matching [selectedCategory].
  List<InventoryItemModel> get filteredItems {
    if (selectedCategory == 'Todos') return items;
    return items
        .where((item) => (item.categoryName ?? '') == selectedCategory)
        .toList();
  }

  int get totalCount => items.length;

  int get lowStockCount =>
      items.where((item) => item.currentQuantity <= item.minimumThreshold).length;

  int get expiringCount => items
      .where((item) => isInventoryExpiringSoon(item.expirationDate, referenceDate))
      .length;

  InventoryStatus statusFor(InventoryItemModel item) {
    return computeInventoryStatus(
      currentQuantity: item.currentQuantity,
      minimumThreshold: item.minimumThreshold,
      expirationDate: item.expirationDate,
      referenceDate: referenceDate,
    );
  }

  InventoryState copyWith({
    List<InventoryItemModel>? items,
    List<InventoryCategoryModel>? categories,
    String? selectedCategory,
    DateTime? referenceDate,
    bool? isLoading,
    bool? isOffline,
    int? pendingSyncCount,
  }) {
    return InventoryState(
      items: items ?? this.items,
      categories: categories ?? this.categories,
      selectedCategory: selectedCategory ?? this.selectedCategory,
      referenceDate: referenceDate ?? this.referenceDate,
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
      pendingSyncCount: pendingSyncCount ?? this.pendingSyncCount,
    );
  }
}

/// Loads and caches inventory items and categories for the active household.
class InventoryController extends Notifier<InventoryState> {
  bool _disposed = false;
  bool _isSyncing = false;
  int _localIdSeq = 0;

  static const _syncEntityTypes = ['inventory_item'];

  @override
  InventoryState build() {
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
      return InventoryState(referenceDate: now);
    }

    Future.microtask(() => _load(householdId));
    return InventoryState(referenceDate: now, isLoading: true);
  }

  /// Selects the active category filter chip.
  void selectCategory(String category) {
    state = state.copyWith(selectedCategory: category);
  }

  /// Creates a new inventory item online and updates state and local cache.
  Future<void> createItem(CreateInventoryItemInput input) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const InventoryFailure('No hay un hogar activo');
    }

    final trimmedName = input.name.trim();
    if (trimmedName.isEmpty) {
      throw const InventoryFailure('El nombre del producto es obligatorio');
    }
    if (input.currentQuantity.isNaN || input.currentQuantity < 0) {
      throw const InventoryFailure('La cantidad debe ser mayor o igual a 0');
    }
    if (input.minimumThreshold.isNaN || input.minimumThreshold < 0) {
      throw const InventoryFailure(
        'El stock mínimo debe ser mayor o igual a 0',
      );
    }
    final normalizedExpiry = _normalizeExpiryDate(input.expirationDate);
    final trimmedBrand = _nullIfEmpty(input.brand);
    final trimmedLocation = _nullIfEmpty(input.location);
    final trimmedCategoryName = _nullIfEmpty(input.categoryName);
    final trimmedUnit = input.unit.trim().isEmpty
        ? 'unidades'
        : input.unit.trim();

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      String? localCategoryId = input.categoryId;
      if (localCategoryId == null && trimmedCategoryName != null) {
        final needle = trimmedCategoryName.toLowerCase();
        for (final category in state.categories) {
          if (category.name.trim().toLowerCase() == needle) {
            localCategoryId = category.id;
            break;
          }
        }
      }
      final now = ref.read(clockProvider)();
      final lastRestockedAt = input.lastRestockedAt ?? now;
      final localId =
          'local-inv-${now.microsecondsSinceEpoch}-${++_localIdSeq}';
      final localItem = InventoryItemModel(
        id: localId,
        householdId: householdId,
        categoryId: localCategoryId,
        categoryName: trimmedCategoryName,
        name: trimmedName,
        brand: trimmedBrand,
        currentQuantity: input.currentQuantity,
        unit: trimmedUnit,
        minimumThreshold: input.minimumThreshold,
        expirationDate: normalizedExpiry,
        location: trimmedLocation,
        lastRestockedAt: lastRestockedAt,
        createdAt: now,
      );
      if (db != null) {
        await db.upsertInventoryItem(_itemToCompanion(householdId, localItem));
        await db.enqueueSyncOperation(
          PendingSyncOperationsCompanion.insert(
            householdId: householdId,
            entityType: 'inventory_item',
            entityId: localId,
            operation: 'CREATE',
            payload: jsonEncode({
              'name': trimmedName,
              'brand': trimmedBrand,
              'current_quantity': input.currentQuantity,
              'unit': trimmedUnit,
              'minimum_threshold': input.minimumThreshold,
              'category_id': localCategoryId,
              'category_name': trimmedCategoryName,
              'expiration_date': normalizedExpiry,
              'location': trimmedLocation,
              'last_restocked_at': lastRestockedAt.toIso8601String(),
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

      final updatedItems = [...state.items, localItem]
        ..sort((a, b) => a.name.compareTo(b.name));
      state = state.copyWith(
        items: updatedItems,
        isOffline: true,
        pendingSyncCount: pendingCount,
      );
      return;
    }

    final gateway = ref.read(inventoryGatewayProvider);
    final updatedCategories = List<InventoryCategoryModel>.of(state.categories);

    var categoryId = input.categoryId;
    if (categoryId == null && trimmedCategoryName != null) {
      final needle = trimmedCategoryName.toLowerCase();
      InventoryCategoryModel? existing;
      for (final category in updatedCategories) {
        if (category.name.trim().toLowerCase() == needle) {
          existing = category;
          break;
        }
      }
      if (existing != null) {
        categoryId = existing.id;
      } else {
        final createdCategory = await gateway.createInventoryCategory(
          householdId: householdId,
          name: trimmedCategoryName,
        );
        categoryId = createdCategory.id;
        updatedCategories
          ..add(createdCategory)
          ..sort((a, b) => a.name.compareTo(b.name));
        if (db != null) {
          await db.upsertInventoryCategory(
            _categoryToCompanion(householdId, createdCategory),
          );
        }
      }
    }

    final normalizedInput = CreateInventoryItemInput(
      name: trimmedName,
      brand: trimmedBrand,
      currentQuantity: input.currentQuantity,
      unit: trimmedUnit,
      minimumThreshold: input.minimumThreshold,
      categoryId: categoryId,
      categoryName: trimmedCategoryName,
      expirationDate: normalizedExpiry,
      location: trimmedLocation,
      lastRestockedAt: input.lastRestockedAt ?? ref.read(clockProvider)(),
    );

    final createdItem = await gateway.createInventoryItem(
      householdId: householdId,
      input: normalizedInput,
    );
    if (db != null) {
      await db.upsertInventoryItem(_itemToCompanion(householdId, createdItem));
    }
    if (_disposed) return;

    final updatedItems = [
      for (final item in state.items)
        if (item.id != createdItem.id) item,
      createdItem,
    ]..sort((a, b) => a.name.compareTo(b.name));

    state = state.copyWith(
      items: updatedItems,
      categories: updatedCategories,
      isOffline: false,
    );
  }

  /// Updates an existing inventory item online, tracking restock timestamp when
  /// quantity increases, and updates state and local cache.
  Future<void> updateItem(
    InventoryItemModel existing,
    CreateInventoryItemInput input,
  ) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const InventoryFailure('No hay un hogar activo');
    }

    final trimmedName = input.name.trim();
    if (trimmedName.isEmpty) {
      throw const InventoryFailure('El nombre del producto es obligatorio');
    }
    if (input.currentQuantity.isNaN || input.currentQuantity < 0) {
      throw const InventoryFailure('La cantidad debe ser mayor o igual a 0');
    }
    if (input.minimumThreshold.isNaN || input.minimumThreshold < 0) {
      throw const InventoryFailure(
        'El stock mínimo debe ser mayor o igual a 0',
      );
    }
    final normalizedExpiry = _normalizeExpiryDate(input.expirationDate);
    final trimmedBrand = _nullIfEmpty(input.brand);
    final trimmedLocation = _nullIfEmpty(input.location);
    final trimmedCategoryName = _nullIfEmpty(input.categoryName);
    final trimmedUnit = input.unit.trim().isEmpty
        ? 'unidades'
        : input.unit.trim();

    final isRestocked = input.currentQuantity > existing.currentQuantity;
    final lastRestockedAt = isRestocked
        ? ref.read(clockProvider)()
        : existing.lastRestockedAt;

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      String? localCategoryId = input.categoryId;
      if (localCategoryId == null && trimmedCategoryName != null) {
        final needle = trimmedCategoryName.toLowerCase();
        for (final category in state.categories) {
          if (category.name.trim().toLowerCase() == needle) {
            localCategoryId = category.id;
            break;
          }
        }
      }
      final updatedItem = existing.copyWith(
        name: trimmedName,
        brand: trimmedBrand,
        currentQuantity: input.currentQuantity,
        unit: trimmedUnit,
        minimumThreshold: input.minimumThreshold,
        categoryId: localCategoryId,
        categoryName: trimmedCategoryName,
        expirationDate: normalizedExpiry,
        location: trimmedLocation,
        lastRestockedAt: lastRestockedAt,
      );
      if (db != null) {
        await db.upsertInventoryItem(_itemToCompanion(householdId, updatedItem));
        await db.enqueueSyncOperation(
          PendingSyncOperationsCompanion.insert(
            householdId: householdId,
            entityType: 'inventory_item',
            entityId: existing.id,
            operation: 'UPDATE',
            payload: jsonEncode({
              'name': trimmedName,
              'brand': trimmedBrand,
              'current_quantity': input.currentQuantity,
              'unit': trimmedUnit,
              'minimum_threshold': input.minimumThreshold,
              'category_id': localCategoryId,
              'category_name': trimmedCategoryName,
              'expiration_date': normalizedExpiry,
              'location': trimmedLocation,
              'last_restocked_at': lastRestockedAt?.toIso8601String(),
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

      final updatedItems = [
        for (final item in state.items)
          if (item.id == updatedItem.id) updatedItem else item,
      ]..sort((a, b) => a.name.compareTo(b.name));
      state = state.copyWith(
        items: updatedItems,
        isOffline: true,
        pendingSyncCount: pendingCount,
      );
      return;
    }

    final gateway = ref.read(inventoryGatewayProvider);
    final updatedCategories = List<InventoryCategoryModel>.of(state.categories);

    var categoryId = input.categoryId;
    if (categoryId == null && trimmedCategoryName != null) {
      final needle = trimmedCategoryName.toLowerCase();
      InventoryCategoryModel? match;
      for (final category in updatedCategories) {
        if (category.name.trim().toLowerCase() == needle) {
          match = category;
          break;
        }
      }
      if (match != null) {
        categoryId = match.id;
      } else {
        final createdCategory = await gateway.createInventoryCategory(
          householdId: householdId,
          name: trimmedCategoryName,
        );
        categoryId = createdCategory.id;
        updatedCategories
          ..add(createdCategory)
          ..sort((a, b) => a.name.compareTo(b.name));
        if (db != null) {
          await db.upsertInventoryCategory(
            _categoryToCompanion(householdId, createdCategory),
          );
        }
      }
    }

    final normalizedInput = CreateInventoryItemInput(
      name: trimmedName,
      brand: trimmedBrand,
      currentQuantity: input.currentQuantity,
      unit: trimmedUnit,
      minimumThreshold: input.minimumThreshold,
      categoryId: categoryId,
      categoryName: trimmedCategoryName,
      expirationDate: normalizedExpiry,
      location: trimmedLocation,
      lastRestockedAt: lastRestockedAt,
    );

    final updatedItem = await gateway.updateInventoryItem(
      householdId: householdId,
      itemId: existing.id,
      input: normalizedInput,
    );
    if (db != null) {
      await db.upsertInventoryItem(_itemToCompanion(householdId, updatedItem));
    }
    if (_disposed) return;

    final updatedItems = [
      for (final item in state.items)
        if (item.id == updatedItem.id) updatedItem else item,
    ]..sort((a, b) => a.name.compareTo(b.name));

    state = state.copyWith(
      items: updatedItems,
      categories: updatedCategories,
      isOffline: false,
    );
  }

  /// Deletes an inventory item online or queues offline (canceling unsynced local ops).
  Future<void> deleteItem(InventoryItemModel item) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const InventoryFailure('No hay un hogar activo');
    }

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      if (db != null) {
        await db.deleteInventoryItem(householdId: householdId, itemId: item.id);
        if (item.id.startsWith('local-inv-')) {
          await db.deletePendingSyncOperationsForEntity(
            householdId: householdId,
            entityType: 'inventory_item',
            entityId: item.id,
          );
        } else {
          await db.enqueueSyncOperation(
            PendingSyncOperationsCompanion.insert(
              householdId: householdId,
              entityType: 'inventory_item',
              entityId: item.id,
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
          : (item.id.startsWith('local-inv-')
                ? state.pendingSyncCount
                : state.pendingSyncCount + 1);
      if (_disposed) return;

      state = state.copyWith(
        items: [
          for (final existing in state.items)
            if (existing.id != item.id) existing,
        ],
        isOffline: true,
        pendingSyncCount: pendingCount,
      );
      return;
    }

    await ref
        .read(inventoryGatewayProvider)
        .deleteInventoryItem(householdId: householdId, itemId: item.id);
    if (db != null) {
      await db.deleteInventoryItem(householdId: householdId, itemId: item.id);
    }
    if (_disposed) return;

    state = state.copyWith(
      items: [
        for (final existing in state.items)
          if (existing.id != item.id) existing,
      ],
      isOffline: false,
    );
  }

  /// Sends an inventory item to the household's first active shopping list
  /// (creating "Lista General" if none exist) and returns the list name.
  Future<String> sendToShoppingList(InventoryItemModel item) {
    final qtyText = item.currentQuantity == item.currentQuantity.roundToDouble()
        ? '${item.currentQuantity.toInt()}'
        : '${item.currentQuantity}';
    final trimmedCategory = item.categoryName?.trim();
    final category = (trimmedCategory != null && trimmedCategory.isNotEmpty)
        ? trimmedCategory
        : 'Otros';
    return ref
        .read(shoppingControllerProvider.notifier)
        .addItemToDefaultList(
          CreateShoppingItemInput(
            itemName: item.name,
            quantity: '$qtyText ${item.unit}',
            category: category,
          ),
        );
  }

  static String? _nullIfEmpty(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _normalizeExpiryDate(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final datePart = trimmed.split('T').first;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(datePart);
    if (match == null) {
      throw const InventoryFailure(
        'La fecha de vencimiento debe usar formato AAAA-MM-DD',
      );
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      throw const InventoryFailure(
        'La fecha de vencimiento debe usar formato AAAA-MM-DD',
      );
    }
    return datePart;
  }

  /// Refreshes inventory data from the remote backend or local cache.
  Future<void> refresh() async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) return;
    await _load(householdId);
  }

  /// Flushes queued offline inventory mutations in FIFO order when online.
  Future<void> syncPendingOperations(String householdId) async {
    if (_isSyncing || _disposed) return;
    _isSyncing = true;
    try {
      final db = ref.read(appDatabaseProvider);
      final online = await ref.read(connectivityMonitorProvider).isOnline();
      if (db == null || !online || _disposed) return;

      final gateway = ref.read(inventoryGatewayProvider);
      final cachedCategories = await db.getInventoryCategoriesForHousehold(
        householdId,
      );
      final knownCategories = <InventoryCategoryModel>[
        for (final row in cachedCategories) _cachedCategoryToModel(row),
      ];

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
          if (op.entityType == 'inventory_item' && op.operation == 'CREATE') {
            final categoryName = _nullIfEmpty(
              payload['category_name'] as String?,
            );
            final categoryId = await _resolveOrCreateSyncCategory(
              gateway: gateway,
              db: db,
              householdId: householdId,
              knownCategories: knownCategories,
              categoryId: payload['category_id'] as String?,
              categoryName: categoryName,
            );
            final lastRestockedRaw = payload['last_restocked_at'] as String?;
            final created = await gateway.createInventoryItem(
              householdId: householdId,
              input: CreateInventoryItemInput(
                name: (payload['name'] ?? '') as String,
                brand: payload['brand'] as String?,
                currentQuantity:
                    (payload['current_quantity'] as num?)?.toDouble() ?? 0.0,
                unit: (payload['unit'] ?? 'unidades') as String,
                minimumThreshold:
                    (payload['minimum_threshold'] as num?)?.toDouble() ?? 0.0,
                categoryId: categoryId,
                categoryName: categoryName,
                expirationDate: payload['expiration_date'] as String?,
                location: payload['location'] as String?,
                lastRestockedAt: lastRestockedRaw != null
                    ? DateTime.tryParse(lastRestockedRaw)
                    : null,
              ),
            );
            await db.replaceInventoryItemId(
              localId: op.entityId,
              syncedItem: _itemToCompanion(householdId, created),
            );
            await db.remapPendingSyncEntityId(
              householdId: householdId,
              entityType: 'inventory_item',
              fromEntityId: op.entityId,
              toEntityId: created.id,
            );
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'inventory_item' &&
              op.operation == 'UPDATE') {
            final categoryName = _nullIfEmpty(
              payload['category_name'] as String?,
            );
            final categoryId = await _resolveOrCreateSyncCategory(
              gateway: gateway,
              db: db,
              householdId: householdId,
              knownCategories: knownCategories,
              categoryId: payload['category_id'] as String?,
              categoryName: categoryName,
            );
            final lastRestockedRaw = payload['last_restocked_at'] as String?;
            final updated = await gateway.updateInventoryItem(
              householdId: householdId,
              itemId: op.entityId,
              input: CreateInventoryItemInput(
                name: (payload['name'] ?? '') as String,
                brand: payload['brand'] as String?,
                currentQuantity:
                    (payload['current_quantity'] as num?)?.toDouble() ?? 0.0,
                unit: (payload['unit'] ?? 'unidades') as String,
                minimumThreshold:
                    (payload['minimum_threshold'] as num?)?.toDouble() ?? 0.0,
                categoryId: categoryId,
                categoryName: categoryName,
                expirationDate: payload['expiration_date'] as String?,
                location: payload['location'] as String?,
                lastRestockedAt: lastRestockedRaw != null
                    ? DateTime.tryParse(lastRestockedRaw)
                    : null,
              ),
            );
            await db.upsertInventoryItem(_itemToCompanion(householdId, updated));
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'inventory_item' &&
              op.operation == 'DELETE') {
            await gateway.deleteInventoryItem(
              householdId: householdId,
              itemId: op.entityId,
            );
            await db.deleteInventoryItem(
              householdId: householdId,
              itemId: op.entityId,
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
          final remote = await gateway.getInventoryData(householdId);
          await db.replaceInventoryDataForHousehold(
            householdId: householdId,
            categories: [
              for (final c in remote.categories)
                _categoryToCompanion(householdId, c),
            ],
            items: [
              for (final i in remote.items) _itemToCompanion(householdId, i),
            ],
          );
          if (_disposed) return;

          final sortedItems = List<InventoryItemModel>.of(remote.items)
            ..sort((a, b) => a.name.compareTo(b.name));
          final sortedCategories = List<InventoryCategoryModel>.of(
            remote.categories,
          )..sort((a, b) => a.name.compareTo(b.name));

          state = state.copyWith(
            items: sortedItems,
            categories: sortedCategories,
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

  Future<String?> _resolveOrCreateSyncCategory({
    required InventoryGateway gateway,
    required AppDatabase db,
    required String householdId,
    required List<InventoryCategoryModel> knownCategories,
    required String? categoryId,
    required String? categoryName,
  }) async {
    if (categoryId != null || categoryName == null) return categoryId;
    final needle = categoryName.toLowerCase();
    for (final category in knownCategories) {
      if (category.name.trim().toLowerCase() == needle) {
        return category.id;
      }
    }
    final createdCategory = await gateway.createInventoryCategory(
      householdId: householdId,
      name: categoryName,
    );
    knownCategories.add(createdCategory);
    await db.upsertInventoryCategory(
      _categoryToCompanion(householdId, createdCategory),
    );
    return createdCategory.id;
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
          .read(inventoryGatewayProvider)
          .getInventoryData(householdId);
      if (_disposed) return;

      if (db != null) {
        await db.replaceInventoryDataForHousehold(
          householdId: householdId,
          categories: [
            for (final c in data.categories) _categoryToCompanion(householdId, c),
          ],
          items: [for (final i in data.items) _itemToCompanion(householdId, i)],
        );
      }

      final pendingCount = db != null
          ? (await db.getPendingSyncOperations(
              householdId,
              entityTypes: _syncEntityTypes,
            )).length
          : 0;
      if (_disposed) return;

      final sortedItems = List<InventoryItemModel>.of(data.items)
        ..sort((a, b) => a.name.compareTo(b.name));
      final sortedCategories = List<InventoryCategoryModel>.of(data.categories)
        ..sort((a, b) => a.name.compareTo(b.name));

      state = state.copyWith(
        items: sortedItems,
        categories: sortedCategories,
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
    final cachedItems = await db.getInventoryItemsForHousehold(householdId);
    final cachedCategories = await db.getInventoryCategoriesForHousehold(
      householdId,
    );
    final pendingOps = await db.getPendingSyncOperations(
      householdId,
      entityTypes: _syncEntityTypes,
    );
    if (_disposed) return;

    state = state.copyWith(
      items: [for (final row in cachedItems) _cachedItemToModel(row)],
      categories: [
        for (final row in cachedCategories) _cachedCategoryToModel(row),
      ],
      isLoading: false,
      isOffline: offline,
      pendingSyncCount: pendingOps.length,
    );
  }

  static CachedInventoryCategoriesCompanion _categoryToCompanion(
    String householdId,
    InventoryCategoryModel category,
  ) {
    return CachedInventoryCategoriesCompanion.insert(
      id: category.id,
      householdId: householdId,
      name: category.name,
      icon: Value(category.icon),
      createdAt: Value(category.createdAt),
    );
  }

  static CachedInventoryItemsCompanion _itemToCompanion(
    String householdId,
    InventoryItemModel item,
  ) {
    return CachedInventoryItemsCompanion.insert(
      id: item.id,
      householdId: householdId,
      categoryId: Value(item.categoryId),
      categoryName: Value(item.categoryName),
      name: item.name,
      brand: Value(item.brand),
      currentQuantity: item.currentQuantity,
      unit: item.unit,
      minimumThreshold: item.minimumThreshold,
      expirationDate: Value(item.expirationDate),
      location: Value(item.location),
      lastRestockedAt: Value(item.lastRestockedAt),
      createdAt: Value(item.createdAt),
    );
  }

  static InventoryCategoryModel _cachedCategoryToModel(
    CachedInventoryCategory row,
  ) {
    return InventoryCategoryModel(
      id: row.id,
      householdId: row.householdId,
      name: row.name,
      icon: row.icon,
      createdAt: row.createdAt,
    );
  }

  static InventoryItemModel _cachedItemToModel(CachedInventoryItem row) {
    return InventoryItemModel(
      id: row.id,
      householdId: row.householdId,
      categoryId: row.categoryId,
      categoryName: row.categoryName,
      name: row.name,
      brand: row.brand,
      currentQuantity: row.currentQuantity,
      unit: row.unit,
      minimumThreshold: row.minimumThreshold,
      expirationDate: row.expirationDate,
      location: row.location,
      lastRestockedAt: row.lastRestockedAt,
      createdAt: row.createdAt,
    );
  }
}

/// Provides the active household [InventoryState].
final inventoryControllerProvider =
    NotifierProvider<InventoryController, InventoryState>(
      InventoryController.new,
    );
