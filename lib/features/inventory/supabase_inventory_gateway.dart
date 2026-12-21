import 'package:home_os_mobile/features/inventory/inventory_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Supabase-backed implementation of [InventoryGateway].
class SupabaseInventoryGateway implements InventoryGateway {
  const SupabaseInventoryGateway(this._client);

  final sb.SupabaseClient _client;

  @override
  Future<InventoryData> getInventoryData(String householdId) async {
    final results = await Future.wait([
      _client
          .from('inventory_items')
          .select('*, category:inventory_categories(id, name, icon)')
          .eq('household_id', householdId)
          .order('name', ascending: true),
      _client
          .from('inventory_categories')
          .select('*')
          .eq('household_id', householdId)
          .order('name', ascending: true),
    ]);

    final itemRows = results[0] as List<dynamic>;
    final categoryRows = results[1] as List<dynamic>;

    return InventoryData(
      items: [
        for (final raw in itemRows)
          _parseItem(Map<String, dynamic>.from(raw as Map)),
      ],
      categories: [
        for (final raw in categoryRows)
          _parseCategory(Map<String, dynamic>.from(raw as Map)),
      ],
    );
  }

  @override
  Future<InventoryCategoryModel> createInventoryCategory({
    required String householdId,
    required String name,
    String icon = 'Package',
  }) async {
    final row = await _client
        .from('inventory_categories')
        .insert({'household_id': householdId, 'name': name, 'icon': icon})
        .select()
        .single();
    return _parseCategory(Map<String, dynamic>.from(row));
  }

  @override
  Future<InventoryItemModel> createInventoryItem({
    required String householdId,
    required CreateInventoryItemInput input,
  }) async {
    final row = await _client
        .from('inventory_items')
        .insert({
          'household_id': householdId,
          'category_id': input.categoryId,
          'name': input.name,
          'brand': input.brand,
          'current_quantity': input.currentQuantity,
          'unit': input.unit,
          'minimum_threshold': input.minimumThreshold,
          'expiration_date': input.expirationDate,
          'location': input.location,
          'last_restocked_at': input.lastRestockedAt?.toIso8601String(),
        })
        .select('*, category:inventory_categories(id, name, icon)')
        .single();
    final parsed = _parseItem(Map<String, dynamic>.from(row));
    if (parsed.categoryName == null && input.categoryName != null) {
      return parsed.copyWith(categoryName: input.categoryName);
    }
    return parsed;
  }

  @override
  Future<InventoryItemModel> updateInventoryItem({
    required String householdId,
    required String itemId,
    required CreateInventoryItemInput input,
  }) async {
    final payload = <String, dynamic>{
      'category_id': input.categoryId,
      'name': input.name,
      'brand': input.brand,
      'current_quantity': input.currentQuantity,
      'unit': input.unit,
      'minimum_threshold': input.minimumThreshold,
      'expiration_date': input.expirationDate,
      'location': input.location,
      if (input.lastRestockedAt != null)
        'last_restocked_at': input.lastRestockedAt!.toIso8601String(),
    };
    final row = await _client
        .from('inventory_items')
        .update(payload)
        .eq('household_id', householdId)
        .eq('id', itemId)
        .select('*, category:inventory_categories(id, name, icon)')
        .single();
    final parsed = _parseItem(Map<String, dynamic>.from(row));
    if (parsed.categoryName == null && input.categoryName != null) {
      return parsed.copyWith(categoryName: input.categoryName);
    }
    return parsed;
  }

  @override
  Future<void> deleteInventoryItem({
    required String householdId,
    required String itemId,
  }) async {
    await _client
        .from('inventory_items')
        .delete()
        .eq('household_id', householdId)
        .eq('id', itemId);
  }

  static InventoryItemModel _parseItem(Map<String, dynamic> map) {
    final category = map['category'];
    String? categoryName;
    if (category is Map) {
      categoryName = category['name'] as String?;
    }
    final lastRestockedRaw = map['last_restocked_at'] as String?;
    final createdAtRaw = map['created_at'] as String?;
    return InventoryItemModel(
      id: map['id'] as String,
      householdId: (map['household_id'] ?? '') as String,
      categoryId: map['category_id'] as String?,
      categoryName: categoryName,
      name: (map['name'] ?? '') as String,
      brand: map['brand'] as String?,
      currentQuantity: (map['current_quantity'] as num?)?.toDouble() ?? 0.0,
      unit: (map['unit'] ?? 'unidades') as String,
      minimumThreshold: (map['minimum_threshold'] as num?)?.toDouble() ?? 0.0,
      expirationDate: map['expiration_date'] as String?,
      location: map['location'] as String?,
      lastRestockedAt: lastRestockedRaw != null
          ? DateTime.tryParse(lastRestockedRaw)
          : null,
      createdAt: createdAtRaw != null ? DateTime.tryParse(createdAtRaw) : null,
    );
  }

  static InventoryCategoryModel _parseCategory(Map<String, dynamic> map) {
    final createdAtRaw = map['created_at'] as String?;
    return InventoryCategoryModel(
      id: map['id'] as String,
      householdId: (map['household_id'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      icon: map['icon'] as String?,
      createdAt: createdAtRaw != null ? DateTime.tryParse(createdAtRaw) : null,
    );
  }
}
