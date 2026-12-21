import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Inventory operation error with a user-facing message.
class InventoryFailure implements Exception {
  const InventoryFailure(this.message);

  final String message;
}

/// Default inventory categories matching HomeOS web.
const defaultInventoryCategories = <String>[
  'Despensa',
  'Limpieza',
  'Botiquín',
  'Baño',
  'Herramientas',
  'Otros',
];

/// Common inventory units matching HomeOS web.
const inventoryUnits = <String>[
  'unidades',
  'kg',
  'g',
  'litros',
  'ml',
  'paquetes',
  'cajas',
  'rollos',
];

const Object _unset = Object();

/// Stock and expiration status derived for an inventory item.
enum InventoryStatus {
  out('Agotado'),
  expiring('Por vencer'),
  low('Stock bajo'),
  ok('Normal');

  const InventoryStatus(this.label);

  final String label;
}

/// Returns whether [expirationDate] is past, today, or within the next 7 days
/// relative to [referenceDate].
bool isInventoryExpiringSoon(String? expirationDate, DateTime referenceDate) {
  if (expirationDate == null) return false;
  final trimmed = expirationDate.trim();
  if (trimmed.isEmpty) return false;
  final parsed = DateTime.tryParse(trimmed);
  if (parsed == null) return false;
  final expiryDay = DateTime(parsed.year, parsed.month, parsed.day);
  final today = DateTime(
    referenceDate.year,
    referenceDate.month,
    referenceDate.day,
  );
  return expiryDay.difference(today).inDays <= 7;
}

/// Computes the display [InventoryStatus] for an inventory item.
InventoryStatus computeInventoryStatus({
  required double currentQuantity,
  required double minimumThreshold,
  required String? expirationDate,
  required DateTime referenceDate,
}) {
  if (currentQuantity <= 0) {
    return InventoryStatus.out;
  }
  if (isInventoryExpiringSoon(expirationDate, referenceDate)) {
    return InventoryStatus.expiring;
  }
  if (currentQuantity <= minimumThreshold) {
    return InventoryStatus.low;
  }
  return InventoryStatus.ok;
}

/// Inventory category mirrored from Supabase `inventory_categories` table.
class InventoryCategoryModel {
  const InventoryCategoryModel({
    required this.id,
    required this.householdId,
    required this.name,
    this.icon,
    this.createdAt,
  });

  final String id;
  final String householdId;
  final String name;
  final String? icon;
  final DateTime? createdAt;
}

/// Inventory item mirrored from Supabase `inventory_items` table.
class InventoryItemModel {
  const InventoryItemModel({
    required this.id,
    required this.householdId,
    this.categoryId,
    this.categoryName,
    required this.name,
    this.brand,
    required this.currentQuantity,
    required this.unit,
    required this.minimumThreshold,
    this.expirationDate,
    this.location,
    this.lastRestockedAt,
    this.createdAt,
  });

  final String id;
  final String householdId;
  final String? categoryId;
  final String? categoryName;
  final String name;
  final String? brand;
  final double currentQuantity;
  final String unit;
  final double minimumThreshold;
  final String? expirationDate;
  final String? location;
  final DateTime? lastRestockedAt;
  final DateTime? createdAt;

  InventoryItemModel copyWith({
    String? id,
    Object? categoryId = _unset,
    Object? categoryName = _unset,
    String? name,
    Object? brand = _unset,
    double? currentQuantity,
    String? unit,
    double? minimumThreshold,
    Object? expirationDate = _unset,
    Object? location = _unset,
    Object? lastRestockedAt = _unset,
    Object? createdAt = _unset,
  }) {
    return InventoryItemModel(
      id: id ?? this.id,
      householdId: householdId,
      categoryId: identical(categoryId, _unset)
          ? this.categoryId
          : categoryId as String?,
      categoryName: identical(categoryName, _unset)
          ? this.categoryName
          : categoryName as String?,
      name: name ?? this.name,
      brand: identical(brand, _unset) ? this.brand : brand as String?,
      currentQuantity: currentQuantity ?? this.currentQuantity,
      unit: unit ?? this.unit,
      minimumThreshold: minimumThreshold ?? this.minimumThreshold,
      expirationDate: identical(expirationDate, _unset)
          ? this.expirationDate
          : expirationDate as String?,
      location: identical(location, _unset)
          ? this.location
          : location as String?,
      lastRestockedAt: identical(lastRestockedAt, _unset)
          ? this.lastRestockedAt
          : lastRestockedAt as DateTime?,
      createdAt: identical(createdAt, _unset)
          ? this.createdAt
          : createdAt as DateTime?,
    );
  }
}

/// Input payload for creating an inventory item record.
class CreateInventoryItemInput {
  const CreateInventoryItemInput({
    required this.name,
    this.brand,
    required this.currentQuantity,
    required this.unit,
    required this.minimumThreshold,
    this.categoryId,
    this.categoryName,
    this.expirationDate,
    this.location,
    this.lastRestockedAt,
  });

  final String name;
  final String? brand;
  final double currentQuantity;
  final String unit;
  final double minimumThreshold;
  final String? categoryId;
  final String? categoryName;
  final String? expirationDate;
  final String? location;
  final DateTime? lastRestockedAt;
}

/// Combined inventory items and categories payload for a household.
class InventoryData {
  const InventoryData({this.items = const [], this.categories = const []});

  final List<InventoryItemModel> items;
  final List<InventoryCategoryModel> categories;
}

/// Contract for fetching and managing household inventory.
abstract class InventoryGateway {
  Future<InventoryData> getInventoryData(String householdId);

  Future<InventoryCategoryModel> createInventoryCategory({
    required String householdId,
    required String name,
    String icon = 'Package',
  });

  Future<InventoryItemModel> createInventoryItem({
    required String householdId,
    required CreateInventoryItemInput input,
  });

  Future<InventoryItemModel> updateInventoryItem({
    required String householdId,
    required String itemId,
    required CreateInventoryItemInput input,
  });

  Future<void> deleteInventoryItem({
    required String householdId,
    required String itemId,
  });
}

/// Safe empty gateway default for unrelated widget tests.
class EmptyInventoryGateway implements InventoryGateway {
  const EmptyInventoryGateway();

  @override
  Future<InventoryData> getInventoryData(String householdId) async {
    return const InventoryData();
  }

  @override
  Future<InventoryCategoryModel> createInventoryCategory({
    required String householdId,
    required String name,
    String icon = 'Package',
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<InventoryItemModel> createInventoryItem({
    required String householdId,
    required CreateInventoryItemInput input,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<InventoryItemModel> updateInventoryItem({
    required String householdId,
    required String itemId,
    required CreateInventoryItemInput input,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteInventoryItem({
    required String householdId,
    required String itemId,
  }) async {
    throw UnimplementedError();
  }
}

/// Provides the active [InventoryGateway] implementation.
final inventoryGatewayProvider = Provider<InventoryGateway>(
  (ref) => const EmptyInventoryGateway(),
);
