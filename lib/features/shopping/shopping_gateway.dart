import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shopping operation error with a user-facing message.
class ShoppingFailure implements Exception {
  const ShoppingFailure(this.message);

  final String message;
}

/// Categories matching HomeOS web shopping screen.
const shoppingCategories = <String>[
  'Supermercado',
  'Verdulería',
  'Carnicería',
  'Limpieza',
  'Farmacia',
  'Ferretería',
  'Otros',
];

/// Units matching HomeOS web shopping screen.
const shoppingUnits = <String>[
  'unidades',
  'kg',
  'g',
  'litros',
  'ml',
  'paquetes',
  'cajas',
  'rollos',
  'bolsas',
];

const Object _unset = Object();

/// Shopping list entity mirrored from Supabase `shopping_lists` table.
class ShoppingListModel {
  const ShoppingListModel({
    required this.id,
    required this.householdId,
    required this.name,
    this.description,
    this.isArchived = false,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String householdId;
  final String name;
  final String? description;
  final bool isArchived;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  ShoppingListModel copyWith({
    String? id,
    String? name,
    Object? description = _unset,
    bool? isArchived,
    Object? createdAt = _unset,
    Object? updatedAt = _unset,
  }) {
    return ShoppingListModel(
      id: id ?? this.id,
      householdId: householdId,
      name: name ?? this.name,
      description: identical(description, _unset)
          ? this.description
          : description as String?,
      isArchived: isArchived ?? this.isArchived,
      createdAt: identical(createdAt, _unset)
          ? this.createdAt
          : createdAt as DateTime?,
      updatedAt: identical(updatedAt, _unset)
          ? this.updatedAt
          : updatedAt as DateTime?,
    );
  }
}

/// Shopping list item entity mirrored from Supabase `shopping_list_items` table.
class ShoppingItemModel {
  const ShoppingItemModel({
    required this.id,
    required this.listId,
    required this.householdId,
    this.addedBy,
    required this.itemName,
    this.quantity,
    this.category,
    this.isPurchased = false,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String listId;
  final String householdId;
  final String? addedBy;
  final String itemName;
  final String? quantity;
  final String? category;
  final bool isPurchased;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  ShoppingItemModel copyWith({
    String? id,
    String? listId,
    Object? addedBy = _unset,
    String? itemName,
    Object? quantity = _unset,
    Object? category = _unset,
    bool? isPurchased,
    Object? createdAt = _unset,
    Object? updatedAt = _unset,
  }) {
    return ShoppingItemModel(
      id: id ?? this.id,
      listId: listId ?? this.listId,
      householdId: householdId,
      addedBy: identical(addedBy, _unset) ? this.addedBy : addedBy as String?,
      itemName: itemName ?? this.itemName,
      quantity: identical(quantity, _unset)
          ? this.quantity
          : quantity as String?,
      category: identical(category, _unset)
          ? this.category
          : category as String?,
      isPurchased: isPurchased ?? this.isPurchased,
      createdAt: identical(createdAt, _unset)
          ? this.createdAt
          : createdAt as DateTime?,
      updatedAt: identical(updatedAt, _unset)
          ? this.updatedAt
          : updatedAt as DateTime?,
    );
  }
}

/// Combined lists and items payload for a household.
class ShoppingData {
  const ShoppingData({
    this.lists = const [],
    this.items = const [],
  });

  final List<ShoppingListModel> lists;
  final List<ShoppingItemModel> items;
}

/// Input payload for creating a shopping list item.
class CreateShoppingItemInput {
  const CreateShoppingItemInput({
    required this.itemName,
    this.quantity,
    this.category = 'Supermercado',
  });

  final String itemName;
  final String? quantity;
  final String? category;
}

/// Contract for household shopping queries and mutations.
abstract class ShoppingGateway {
  Future<ShoppingData> getShoppingData(String householdId);

  Future<ShoppingListModel> createShoppingList({
    required String householdId,
    required String name,
  });

  Future<ShoppingListModel> updateShoppingList({
    required String householdId,
    required String listId,
    String? name,
    bool? isArchived,
  });

  Future<void> deleteShoppingList({
    required String householdId,
    required String listId,
  });

  Future<ShoppingItemModel> addShoppingItem({
    required String householdId,
    required String listId,
    required String addedBy,
    required CreateShoppingItemInput input,
  });

  Future<ShoppingItemModel> updateItemPurchased({
    required String householdId,
    required String itemId,
    required bool isPurchased,
  });

  Future<ShoppingItemModel> updateShoppingItem({
    required String householdId,
    required String itemId,
    required CreateShoppingItemInput input,
  });

  Future<void> deleteShoppingItem({
    required String householdId,
    required String itemId,
  });
}

/// Safe empty default for unrelated widget tests.
class EmptyShoppingGateway implements ShoppingGateway {
  const EmptyShoppingGateway();

  @override
  Future<ShoppingData> getShoppingData(String householdId) async =>
      const ShoppingData();

  @override
  Future<ShoppingListModel> createShoppingList({
    required String householdId,
    required String name,
  }) {
    throw UnimplementedError('ShoppingGateway not configured');
  }

  @override
  Future<ShoppingListModel> updateShoppingList({
    required String householdId,
    required String listId,
    String? name,
    bool? isArchived,
  }) {
    throw UnimplementedError('ShoppingGateway not configured');
  }

  @override
  Future<void> deleteShoppingList({
    required String householdId,
    required String listId,
  }) {
    throw UnimplementedError('ShoppingGateway not configured');
  }

  @override
  Future<ShoppingItemModel> addShoppingItem({
    required String householdId,
    required String listId,
    required String addedBy,
    required CreateShoppingItemInput input,
  }) {
    throw UnimplementedError('ShoppingGateway not configured');
  }

  @override
  Future<ShoppingItemModel> updateItemPurchased({
    required String householdId,
    required String itemId,
    required bool isPurchased,
  }) {
    throw UnimplementedError('ShoppingGateway not configured');
  }

  @override
  Future<ShoppingItemModel> updateShoppingItem({
    required String householdId,
    required String itemId,
    required CreateShoppingItemInput input,
  }) {
    throw UnimplementedError('ShoppingGateway not configured');
  }

  @override
  Future<void> deleteShoppingItem({
    required String householdId,
    required String itemId,
  }) {
    throw UnimplementedError('ShoppingGateway not configured');
  }
}

/// Provides the active [ShoppingGateway] implementation.
final shoppingGatewayProvider = Provider<ShoppingGateway>(
  (ref) => const EmptyShoppingGateway(),
);
