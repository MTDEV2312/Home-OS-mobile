import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_controller.dart';
import 'package:home_os_mobile/features/shopping/shopping_gateway.dart';

const Object _unset = Object();

/// State of household shopping lists, items, and offline sync status.
class ShoppingState {
  const ShoppingState({
    this.lists = const [],
    this.items = const [],
    this.activeListId,
    this.showArchived = false,
    this.isLoading = false,
    this.isOffline = false,
    this.pendingSyncCount = 0,
  });

  final List<ShoppingListModel> lists;
  final List<ShoppingItemModel> items;
  final String? activeListId;
  final bool showArchived;
  final bool isLoading;
  final bool isOffline;
  final int pendingSyncCount;

  List<ShoppingListModel> get visibleLists =>
      lists.where((l) => l.isArchived == showArchived).toList();

  ShoppingListModel? get activeList {
    final available = visibleLists;
    if (available.isEmpty) return null;
    if (activeListId != null) {
      for (final list in available) {
        if (list.id == activeListId) return list;
      }
    }
    return available.first;
  }

  List<ShoppingItemModel> itemsForList(String listId) =>
      items.where((i) => i.listId == listId).toList();

  List<ShoppingItemModel> get activeItems {
    final list = activeList;
    if (list == null) return const [];
    return itemsForList(list.id);
  }

  int purchasedCountForList(String listId) =>
      items.where((i) => i.listId == listId && i.isPurchased).length;

  double get activeProgress {
    final current = activeItems;
    if (current.isEmpty) return 0.0;
    final bought = current.where((i) => i.isPurchased).length;
    return bought / current.length;
  }

  ShoppingState copyWith({
    List<ShoppingListModel>? lists,
    List<ShoppingItemModel>? items,
    Object? activeListId = _unset,
    bool? showArchived,
    bool? isLoading,
    bool? isOffline,
    int? pendingSyncCount,
  }) {
    return ShoppingState(
      lists: lists ?? this.lists,
      items: items ?? this.items,
      activeListId: identical(activeListId, _unset)
          ? this.activeListId
          : activeListId as String?,
      showArchived: showArchived ?? this.showArchived,
      isLoading: isLoading ?? this.isLoading,
      isOffline: isOffline ?? this.isOffline,
      pendingSyncCount: pendingSyncCount ?? this.pendingSyncCount,
    );
  }
}

/// Loads, caches, and manages shopping lists and items for the active household.
class ShoppingController extends Notifier<ShoppingState> {
  bool _disposed = false;
  bool _isSyncing = false;
  int _localIdSeq = 0;

  static const _syncEntityTypes = ['shopping_list', 'shopping_list_item'];

  @override
  ShoppingState build() {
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
      return const ShoppingState();
    }

    Future.microtask(() => _load(householdId));
    return const ShoppingState(isLoading: true);
  }

  void selectList(String listId) {
    state = state.copyWith(activeListId: listId);
  }

  /// Switches between active and archived shopping lists.
  void setShowArchived(bool value) {
    final matching = state.lists.where((l) => l.isArchived == value).toList();
    state = state.copyWith(
      showArchived: value,
      activeListId: matching.isNotEmpty ? matching.first.id : null,
    );
  }

  /// Renames a shopping list online or queues offline and updates SQLite cache.
  Future<void> renameList(ShoppingListModel list, String newName) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const ShoppingFailure('No hay un hogar activo');
    }
    final trimmed = newName.trim();
    if (trimmed.isEmpty) {
      throw const ShoppingFailure('El nombre es requerido');
    }

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final updated = list.copyWith(
        name: trimmed,
        updatedAt: ref.read(clockProvider)(),
      );
      if (db != null) {
        await db.upsertShoppingList(_listToCompanion(householdId, updated));
      }
      final pendingCount = await _enqueueShoppingSync(
        db: db,
        householdId: householdId,
        entityType: 'shopping_list',
        entityId: list.id,
        operation: 'UPDATE',
        payload: {'name': trimmed},
      );
      if (!_disposed) {
        state = state.copyWith(
          lists: [
            for (final l in state.lists)
              if (l.id == updated.id) updated else l,
          ],
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      return;
    }

    final updated = await ref
        .read(shoppingGatewayProvider)
        .updateShoppingList(
          householdId: householdId,
          listId: list.id,
          name: trimmed,
        );
    if (db != null) {
      await db.upsertShoppingList(_listToCompanion(householdId, updated));
    }
    if (!_disposed) {
      state = state.copyWith(
        lists: [
          for (final l in state.lists)
            if (l.id == updated.id) updated else l,
        ],
      );
    }
  }

  /// Archives or restores a shopping list online or queues offline.
  Future<void> setListArchived(ShoppingListModel list, bool isArchived) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) return;

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final updated = list.copyWith(
        isArchived: isArchived,
        updatedAt: ref.read(clockProvider)(),
      );
      if (db != null) {
        await db.upsertShoppingList(_listToCompanion(householdId, updated));
      }
      final pendingCount = await _enqueueShoppingSync(
        db: db,
        householdId: householdId,
        entityType: 'shopping_list',
        entityId: list.id,
        operation: 'UPDATE',
        payload: {'is_archived': isArchived},
      );
      if (!_disposed) {
        final nextLists = [
          for (final l in state.lists)
            if (l.id == updated.id) updated else l,
        ];
        final visible = nextLists
            .where((l) => l.isArchived == state.showArchived)
            .toList();
        final nextActive =
            state.activeListId != null &&
                visible.any((l) => l.id == state.activeListId)
            ? state.activeListId
            : (visible.isNotEmpty ? visible.first.id : null);
        state = state.copyWith(
          lists: nextLists,
          activeListId: nextActive,
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      return;
    }

    final updated = await ref
        .read(shoppingGatewayProvider)
        .updateShoppingList(
          householdId: householdId,
          listId: list.id,
          isArchived: isArchived,
        );
    if (db != null) {
      await db.upsertShoppingList(_listToCompanion(householdId, updated));
    }
    if (!_disposed) {
      final nextLists = [
        for (final l in state.lists)
          if (l.id == updated.id) updated else l,
      ];
      final visible = nextLists
          .where((l) => l.isArchived == state.showArchived)
          .toList();
      final nextActive =
          state.activeListId != null &&
              visible.any((l) => l.id == state.activeListId)
          ? state.activeListId
          : (visible.isNotEmpty ? visible.first.id : null);
      state = state.copyWith(lists: nextLists, activeListId: nextActive);
    }
  }

  /// Deletes a shopping list and its child items online or queues offline.
  Future<void> deleteList(ShoppingListModel list) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) return;

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final isLocalOnly = list.id.startsWith('local-list-');
      final childItemIds = state.items
          .where((i) => i.listId == list.id)
          .map((i) => i.id)
          .toList();
      var pendingCount = state.pendingSyncCount;
      if (db != null) {
        await db.deletePendingSyncOperationsForShoppingList(
          householdId: householdId,
          listId: list.id,
          itemIds: childItemIds,
        );
        await db.deleteShoppingList(householdId: householdId, listId: list.id);
      }
      if (!isLocalOnly) {
        pendingCount = await _enqueueShoppingSync(
          db: db,
          householdId: householdId,
          entityType: 'shopping_list',
          entityId: list.id,
          operation: 'DELETE',
          payload: const {},
        );
      } else if (db != null) {
        pendingCount = (await db.getPendingSyncOperations(
          householdId,
          entityTypes: _syncEntityTypes,
        )).length;
      }
      if (!_disposed) {
        final nextLists = [
          for (final l in state.lists)
            if (l.id != list.id) l,
        ];
        final nextItems = [
          for (final i in state.items)
            if (i.listId != list.id) i,
        ];
        final visible = nextLists
            .where((l) => l.isArchived == state.showArchived)
            .toList();
        state = state.copyWith(
          lists: nextLists,
          items: nextItems,
          activeListId: visible.isNotEmpty ? visible.first.id : null,
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      return;
    }

    await ref
        .read(shoppingGatewayProvider)
        .deleteShoppingList(householdId: householdId, listId: list.id);
    if (db != null) {
      await db.deleteShoppingList(householdId: householdId, listId: list.id);
    }
    if (!_disposed) {
      final nextLists = [
        for (final l in state.lists)
          if (l.id != list.id) l,
      ];
      final nextItems = [
        for (final i in state.items)
          if (i.listId != list.id) i,
      ];
      final visible = nextLists
          .where((l) => l.isArchived == state.showArchived)
          .toList();
      state = state.copyWith(
        lists: nextLists,
        items: nextItems,
        activeListId: visible.isNotEmpty ? visible.first.id : null,
      );
    }
  }

  /// Creates a shopping list online, caches it in SQLite, and selects it.
  Future<void> createList(String name) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const ShoppingFailure('No hay un hogar activo');
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ShoppingFailure('El nombre es requerido');
    }

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final now = ref.read(clockProvider)();
      final localId =
          'local-list-${now.microsecondsSinceEpoch}-${++_localIdSeq}';
      final localList = ShoppingListModel(
        id: localId,
        householdId: householdId,
        name: trimmed,
        createdAt: now,
        updatedAt: now,
      );
      if (db != null) {
        await db.upsertShoppingList(_listToCompanion(householdId, localList));
      }
      final pendingCount = await _enqueueShoppingSync(
        db: db,
        householdId: householdId,
        entityType: 'shopping_list',
        entityId: localId,
        operation: 'CREATE',
        payload: {'name': trimmed},
      );
      if (!_disposed) {
        state = state.copyWith(
          lists: [localList, ...state.lists],
          activeListId: localId,
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      return;
    }

    final created = await ref
        .read(shoppingGatewayProvider)
        .createShoppingList(householdId: householdId, name: trimmed);
    if (db != null) {
      await db.upsertShoppingList(_listToCompanion(householdId, created));
    }
    if (!_disposed) {
      state = state.copyWith(
        lists: [created, ...state.lists],
        activeListId: created.id,
      );
    }
  }

  /// Adds an item to the active shopping list online or queues offline.
  Future<void> addItem(CreateShoppingItemInput input) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    final activeListId = state.activeList?.id;
    final userId = ref.read(currentAuthUserProvider)?.id;
    if (householdId == null || activeListId == null || userId == null) {
      throw const ShoppingFailure('No hay una lista o usuario activo');
    }
    final trimmed = input.itemName.trim();
    if (trimmed.isEmpty) {
      throw const ShoppingFailure('El producto es requerido');
    }

    final normalized = CreateShoppingItemInput(
      itemName: trimmed,
      quantity: input.quantity,
      category: input.category,
    );
    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final now = ref.read(clockProvider)();
      final localId =
          'local-item-${now.microsecondsSinceEpoch}-${++_localIdSeq}';
      final localItem = ShoppingItemModel(
        id: localId,
        listId: activeListId,
        householdId: householdId,
        addedBy: userId,
        itemName: normalized.itemName,
        quantity: normalized.quantity,
        category: normalized.category,
        isPurchased: false,
        createdAt: now,
        updatedAt: now,
      );
      if (db != null) {
        await db.upsertShoppingListItem(
          _itemToCompanion(householdId, localItem),
        );
      }
      final pendingCount = await _enqueueShoppingSync(
        db: db,
        householdId: householdId,
        entityType: 'shopping_list_item',
        entityId: localId,
        operation: 'CREATE',
        payload: {
          'list_id': activeListId,
          'added_by': userId,
          'item_name': normalized.itemName,
          'quantity': normalized.quantity,
          'category': normalized.category,
        },
      );
      if (!_disposed) {
        state = state.copyWith(
          items: [...state.items, localItem],
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      return;
    }

    final created = await ref
        .read(shoppingGatewayProvider)
        .addShoppingItem(
          householdId: householdId,
          listId: activeListId,
          addedBy: userId,
          input: normalized,
        );
    if (db != null) {
      await db.upsertShoppingListItem(_itemToCompanion(householdId, created));
    }
    if (!_disposed) {
      state = state.copyWith(items: [...state.items, created]);
    }
  }

  /// Adds an item to the first active shopping list, creating "Lista General"
  /// if the household has no active lists. Returns the destination list name.
  Future<String> addItemToDefaultList(CreateShoppingItemInput input) async {
    if (state.isLoading || state.lists.isEmpty) {
      await refresh();
    }

    ShoppingListModel? targetList;
    for (final list in state.lists) {
      if (!list.isArchived) {
        targetList = list;
        break;
      }
    }

    if (targetList == null) {
      await createList('Lista General');
      if (state.lists.isEmpty) {
        throw const ShoppingFailure('No se pudo crear la lista de compras');
      }
      targetList = state.lists.first;
    }

    state = state.copyWith(showArchived: false, activeListId: targetList.id);
    await addItem(input);
    return targetList.name;
  }

  /// Updates an existing shopping item online or queues offline.
  Future<void> updateItem(
    ShoppingItemModel item,
    CreateShoppingItemInput input,
  ) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) {
      throw const ShoppingFailure('No hay un hogar activo');
    }
    final trimmed = input.itemName.trim();
    if (trimmed.isEmpty) {
      throw const ShoppingFailure('El producto es requerido');
    }

    final normalized = CreateShoppingItemInput(
      itemName: trimmed,
      quantity: input.quantity,
      category: input.category,
    );
    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final updated = item.copyWith(
        itemName: normalized.itemName,
        quantity: normalized.quantity,
        category: normalized.category,
        updatedAt: ref.read(clockProvider)(),
      );
      if (db != null) {
        await db.upsertShoppingListItem(_itemToCompanion(householdId, updated));
      }
      final pendingCount = await _enqueueShoppingSync(
        db: db,
        householdId: householdId,
        entityType: 'shopping_list_item',
        entityId: item.id,
        operation: 'UPDATE',
        payload: {
          'item_name': normalized.itemName,
          'quantity': normalized.quantity,
          'category': normalized.category,
        },
      );
      if (!_disposed) {
        state = state.copyWith(
          items: [
            for (final i in state.items)
              if (i.id == updated.id) updated else i,
          ],
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      return;
    }

    final updated = await ref
        .read(shoppingGatewayProvider)
        .updateShoppingItem(
          householdId: householdId,
          itemId: item.id,
          input: normalized,
        );
    if (db != null) {
      await db.upsertShoppingListItem(_itemToCompanion(householdId, updated));
    }
    if (!_disposed) {
      state = state.copyWith(
        items: [
          for (final i in state.items)
            if (i.id == updated.id) updated else i,
        ],
      );
    }
  }

  /// Deletes a shopping item online or queues offline.
  Future<void> deleteItem(ShoppingItemModel item) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) return;

    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final isLocalOnly = item.id.startsWith('local-item-');
      var pendingCount = state.pendingSyncCount;
      if (db != null) {
        await db.deleteShoppingListItem(
          householdId: householdId,
          itemId: item.id,
        );
        await db.deletePendingSyncOperationsForEntity(
          householdId: householdId,
          entityType: 'shopping_list_item',
          entityId: item.id,
        );
      }
      if (!isLocalOnly) {
        pendingCount = await _enqueueShoppingSync(
          db: db,
          householdId: householdId,
          entityType: 'shopping_list_item',
          entityId: item.id,
          operation: 'DELETE',
          payload: const {},
        );
      } else if (db != null) {
        pendingCount = (await db.getPendingSyncOperations(
          householdId,
          entityTypes: _syncEntityTypes,
        )).length;
      }
      if (!_disposed) {
        state = state.copyWith(
          items: [
            for (final i in state.items)
              if (i.id != item.id) i,
          ],
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      return;
    }

    await ref
        .read(shoppingGatewayProvider)
        .deleteShoppingItem(householdId: householdId, itemId: item.id);
    if (db != null) {
      await db.deleteShoppingListItem(
        householdId: householdId,
        itemId: item.id,
      );
    }
    if (!_disposed) {
      state = state.copyWith(
        items: [
          for (final i in state.items)
            if (i.id != item.id) i,
        ],
      );
    }
  }

  /// Toggles an item's purchased status online or queues offline.
  Future<void> toggleItemPurchased(ShoppingItemModel item) async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null) return;

    final nextPurchased = !item.isPurchased;
    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      final updated = item.copyWith(
        isPurchased: nextPurchased,
        updatedAt: ref.read(clockProvider)(),
      );
      if (db != null) {
        await db.upsertShoppingListItem(_itemToCompanion(householdId, updated));
      }
      final pendingCount = await _enqueueShoppingSync(
        db: db,
        householdId: householdId,
        entityType: 'shopping_list_item',
        entityId: item.id,
        operation: 'TOGGLE_PURCHASED',
        payload: {'is_purchased': nextPurchased},
      );
      if (!_disposed) {
        state = state.copyWith(
          items: [
            for (final i in state.items)
              if (i.id == updated.id) updated else i,
          ],
          isOffline: true,
          pendingSyncCount: pendingCount,
        );
      }
      return;
    }

    final updated = await ref
        .read(shoppingGatewayProvider)
        .updateItemPurchased(
          householdId: householdId,
          itemId: item.id,
          isPurchased: nextPurchased,
        );
    if (db != null) {
      await db.upsertShoppingListItem(_itemToCompanion(householdId, updated));
    }
    if (!_disposed) {
      state = state.copyWith(
        items: [
          for (final i in state.items)
            if (i.id == updated.id) updated else i,
        ],
      );
    }
  }

  Future<int> _enqueueShoppingSync({
    required AppDatabase? db,
    required String householdId,
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, Object?> payload,
  }) async {
    if (db == null) {
      return state.pendingSyncCount + 1;
    }
    await db.enqueueSyncOperation(
      PendingSyncOperationsCompanion.insert(
        householdId: householdId,
        entityType: entityType,
        entityId: entityId,
        operation: operation,
        payload: jsonEncode(payload),
      ),
    );
    return (await db.getPendingSyncOperations(
      householdId,
      entityTypes: _syncEntityTypes,
    )).length;
  }

  /// Reloads shopping lists and items for the active household.
  Future<void> refresh() async {
    final householdId = ref
        .read(householdControllerProvider)
        .activeHousehold
        ?.household
        .id;
    if (householdId == null || _disposed) return;
    await _load(householdId);
  }

  /// Flushes queued offline shopping mutations in FIFO order when back online.
  Future<void> syncPendingOperations(String householdId) async {
    if (_isSyncing || _disposed) return;
    _isSyncing = true;
    try {
      final db = ref.read(appDatabaseProvider);
      final online = await ref.read(connectivityMonitorProvider).isOnline();
      if (db == null || !online || _disposed) return;

      var trackedActiveListId = state.activeListId;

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
          if (op.entityType == 'shopping_list' && op.operation == 'CREATE') {
            final created = await ref
                .read(shoppingGatewayProvider)
                .createShoppingList(
                  householdId: householdId,
                  name: (payload['name'] ?? '') as String,
                );
            await db.replaceShoppingListId(
              householdId: householdId,
              localListId: op.entityId,
              syncedList: _listToCompanion(householdId, created),
            );
            if (trackedActiveListId == op.entityId) {
              trackedActiveListId = created.id;
            }
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'shopping_list_item' &&
              op.operation == 'CREATE') {
            final listId = (payload['list_id'] ?? '') as String;
            final addedBy =
                (payload['added_by'] as String?) ??
                ref.read(currentAuthUserProvider)?.id;
            if (listId.isEmpty || addedBy == null) break;
            final created = await ref
                .read(shoppingGatewayProvider)
                .addShoppingItem(
                  householdId: householdId,
                  listId: listId,
                  addedBy: addedBy,
                  input: CreateShoppingItemInput(
                    itemName: (payload['item_name'] ?? '') as String,
                    quantity: payload['quantity'] as String?,
                    category: payload['category'] as String?,
                  ),
                );
            await db.replaceShoppingItemId(
              localItemId: op.entityId,
              syncedItem: _itemToCompanion(householdId, created),
            );
            await db.remapPendingSyncEntityId(
              householdId: householdId,
              entityType: 'shopping_list_item',
              fromEntityId: op.entityId,
              toEntityId: created.id,
            );
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'shopping_list' &&
              op.operation == 'UPDATE') {
            final updated = await ref
                .read(shoppingGatewayProvider)
                .updateShoppingList(
                  householdId: householdId,
                  listId: op.entityId,
                  name: payload['name'] as String?,
                  isArchived: payload['is_archived'] as bool?,
                );
            await db.upsertShoppingList(_listToCompanion(householdId, updated));
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'shopping_list' &&
              op.operation == 'DELETE') {
            await ref
                .read(shoppingGatewayProvider)
                .deleteShoppingList(
                  householdId: householdId,
                  listId: op.entityId,
                );
            await db.deleteShoppingList(
              householdId: householdId,
              listId: op.entityId,
            );
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'shopping_list_item' &&
              op.operation == 'UPDATE') {
            final updated = await ref
                .read(shoppingGatewayProvider)
                .updateShoppingItem(
                  householdId: householdId,
                  itemId: op.entityId,
                  input: CreateShoppingItemInput(
                    itemName: (payload['item_name'] ?? '') as String,
                    quantity: payload['quantity'] as String?,
                    category: payload['category'] as String?,
                  ),
                );
            await db.upsertShoppingListItem(
              _itemToCompanion(householdId, updated),
            );
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'shopping_list_item' &&
              op.operation == 'DELETE') {
            await ref
                .read(shoppingGatewayProvider)
                .deleteShoppingItem(
                  householdId: householdId,
                  itemId: op.entityId,
                );
            await db.deleteShoppingListItem(
              householdId: householdId,
              itemId: op.entityId,
            );
            await db.deletePendingSyncOperation(op.id);
          } else if (op.entityType == 'shopping_list_item' &&
              op.operation == 'TOGGLE_PURCHASED') {
            final isPurchased = (payload['is_purchased'] as bool?) ?? false;
            final updated = await ref
                .read(shoppingGatewayProvider)
                .updateItemPurchased(
                  householdId: householdId,
                  itemId: op.entityId,
                  isPurchased: isPurchased,
                );
            await db.upsertShoppingListItem(
              _itemToCompanion(householdId, updated),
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
          final remote = await ref
              .read(shoppingGatewayProvider)
              .getShoppingData(householdId);
          await _cacheData(db, householdId, remote);
          final visible = remote.lists
              .where((l) => l.isArchived == state.showArchived)
              .toList();
          final nextActiveId =
              trackedActiveListId != null &&
                  visible.any((l) => l.id == trackedActiveListId)
              ? trackedActiveListId
              : (visible.isNotEmpty ? visible.first.id : null);
          if (!_disposed) {
            state = state.copyWith(
              lists: remote.lists,
              items: remote.items,
              activeListId: nextActiveId,
              isLoading: false,
              isOffline: false,
              pendingSyncCount: 0,
            );
          }
        } catch (_) {
          final cached = await _readCachedData(db, householdId);
          if (!_disposed) {
            state = state.copyWith(
              lists: cached.lists,
              items: cached.items,
              activeListId: trackedActiveListId,
              isLoading: false,
              isOffline: true,
              pendingSyncCount: 0,
            );
          }
        }
      } else {
        final cached = await _readCachedData(db, householdId);
        if (!_disposed) {
          state = state.copyWith(
            lists: cached.lists,
            items: cached.items,
            activeListId: trackedActiveListId,
            isLoading: false,
            isOffline: true,
            pendingSyncCount: remaining,
          );
        }
      }
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _load(String householdId) async {
    final db = ref.read(appDatabaseProvider);
    final online = await ref.read(connectivityMonitorProvider).isOnline();

    if (online && db != null) {
      final pending = await db.getPendingSyncOperations(
        householdId,
        entityTypes: _syncEntityTypes,
      );
      if (pending.isNotEmpty) {
        await syncPendingOperations(householdId);
        return;
      }
    }

    ShoppingData data;
    var isOffline = !online;

    if (online) {
      try {
        data = await ref
            .read(shoppingGatewayProvider)
            .getShoppingData(householdId);
        if (db != null) {
          await _cacheData(db, householdId, data);
        }
        isOffline = false;
      } catch (_) {
        data = db != null
            ? await _readCachedData(db, householdId)
            : const ShoppingData();
        isOffline = true;
      }
    } else {
      data = db != null
          ? await _readCachedData(db, householdId)
          : const ShoppingData();
    }

    final pendingSyncCount = db != null
        ? (await db.getPendingSyncOperations(
            householdId,
            entityTypes: _syncEntityTypes,
          )).length
        : 0;

    final visible = data.lists
        .where((l) => l.isArchived == state.showArchived)
        .toList();
    final currentActive = state.activeListId;
    final nextActiveId =
        currentActive != null && visible.any((l) => l.id == currentActive)
        ? currentActive
        : (visible.isNotEmpty ? visible.first.id : null);

    if (!_disposed) {
      state = state.copyWith(
        lists: data.lists,
        items: data.items,
        activeListId: nextActiveId,
        isLoading: false,
        isOffline: isOffline,
        pendingSyncCount: pendingSyncCount,
      );
    }
  }

  CachedShoppingListsCompanion _listToCompanion(
    String householdId,
    ShoppingListModel list,
  ) {
    return CachedShoppingListsCompanion.insert(
      id: list.id,
      householdId: householdId,
      name: list.name,
      description: Value(list.description),
      isArchived: Value(list.isArchived),
      createdAt: Value(list.createdAt),
      updatedAt: Value(list.updatedAt),
    );
  }

  CachedShoppingListItemsCompanion _itemToCompanion(
    String householdId,
    ShoppingItemModel item,
  ) {
    return CachedShoppingListItemsCompanion.insert(
      id: item.id,
      listId: item.listId,
      householdId: householdId,
      addedBy: Value(item.addedBy),
      itemName: item.itemName,
      quantity: Value(item.quantity),
      category: Value(item.category),
      isPurchased: Value(item.isPurchased),
      createdAt: Value(item.createdAt),
      updatedAt: Value(item.updatedAt),
    );
  }

  Future<void> _cacheData(
    AppDatabase db,
    String householdId,
    ShoppingData data,
  ) {
    return db.replaceShoppingDataForHousehold(
      householdId: householdId,
      lists: [for (final l in data.lists) _listToCompanion(householdId, l)],
      items: [for (final i in data.items) _itemToCompanion(householdId, i)],
    );
  }

  Future<ShoppingData> _readCachedData(
    AppDatabase db,
    String householdId,
  ) async {
    final listRows = await db.getShoppingListsForHousehold(householdId);
    final itemRows = await db.getShoppingItemsForHousehold(householdId);
    return ShoppingData(
      lists: [
        for (final r in listRows)
          ShoppingListModel(
            id: r.id,
            householdId: r.householdId,
            name: r.name,
            description: r.description,
            isArchived: r.isArchived,
            createdAt: r.createdAt,
            updatedAt: r.updatedAt,
          ),
      ],
      items: [
        for (final r in itemRows)
          ShoppingItemModel(
            id: r.id,
            listId: r.listId,
            householdId: r.householdId,
            addedBy: r.addedBy,
            itemName: r.itemName,
            quantity: r.quantity,
            category: r.category,
            isPurchased: r.isPurchased,
            createdAt: r.createdAt,
            updatedAt: r.updatedAt,
          ),
      ],
    );
  }
}

final shoppingControllerProvider =
    NotifierProvider<ShoppingController, ShoppingState>(ShoppingController.new);
