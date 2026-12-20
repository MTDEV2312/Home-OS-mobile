import 'package:home_os_mobile/features/shopping/shopping_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Supabase-backed implementation of [ShoppingGateway].
class SupabaseShoppingGateway implements ShoppingGateway {
  const SupabaseShoppingGateway(this._client);

  final sb.SupabaseClient _client;

  @override
  Future<ShoppingData> getShoppingData(String householdId) async {
    try {
      final listRows = await _client
          .from('shopping_lists')
          .select('*')
          .eq('household_id', householdId)
          .order('created_at', ascending: false);
      final lists = [
        for (final raw in listRows as List<dynamic>)
          _parseList(Map<String, dynamic>.from(raw as Map)),
      ];
      if (lists.isEmpty) {
        return const ShoppingData();
      }
      final listIds = [for (final l in lists) l.id];
      final itemRows = await _client
          .from('shopping_list_items')
          .select('*')
          .inFilter('list_id', listIds)
          .order('created_at', ascending: true);
      final items = [
        for (final raw in itemRows as List<dynamic>)
          _parseItem(
            Map<String, dynamic>.from(raw as Map),
            householdId: householdId,
          ),
      ];
      return ShoppingData(lists: lists, items: items);
    } on sb.PostgrestException catch (e) {
      throw ShoppingFailure(e.message);
    }
  }

  @override
  Future<ShoppingListModel> createShoppingList({
    required String householdId,
    required String name,
  }) async {
    try {
      final row = await _client
          .from('shopping_lists')
          .insert({
            'household_id': householdId,
            'name': name,
          })
          .select()
          .single();
      return _parseList(Map<String, dynamic>.from(row));
    } on sb.PostgrestException catch (e) {
      throw ShoppingFailure(e.message);
    }
  }

  @override
  Future<ShoppingListModel> updateShoppingList({
    required String householdId,
    required String listId,
    String? name,
    bool? isArchived,
  }) async {
    try {
      final updates = <String, Object?>{
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (name != null) updates['name'] = name;
      if (isArchived != null) updates['is_archived'] = isArchived;

      final row = await _client
          .from('shopping_lists')
          .update(updates)
          .eq('id', listId)
          .eq('household_id', householdId)
          .select()
          .single();
      return _parseList(Map<String, dynamic>.from(row));
    } on sb.PostgrestException catch (e) {
      throw ShoppingFailure(e.message);
    }
  }

  @override
  Future<void> deleteShoppingList({
    required String householdId,
    required String listId,
  }) async {
    try {
      await _client.from('shopping_list_items').delete().eq('list_id', listId);
      await _client
          .from('shopping_lists')
          .delete()
          .eq('id', listId)
          .eq('household_id', householdId);
    } on sb.PostgrestException catch (e) {
      throw ShoppingFailure(e.message);
    }
  }

  @override
  Future<ShoppingItemModel> addShoppingItem({
    required String householdId,
    required String listId,
    required String addedBy,
    required CreateShoppingItemInput input,
  }) async {
    try {
      final row = await _client
          .from('shopping_list_items')
          .insert({
            'list_id': listId,
            'added_by': addedBy,
            'item_name': input.itemName,
            'quantity': input.quantity,
            'category': input.category,
          })
          .select()
          .single();
      return _parseItem(
        Map<String, dynamic>.from(row),
        householdId: householdId,
      );
    } on sb.PostgrestException catch (e) {
      throw ShoppingFailure(e.message);
    }
  }

  @override
  Future<ShoppingItemModel> updateItemPurchased({
    required String householdId,
    required String itemId,
    required bool isPurchased,
  }) async {
    try {
      final row = await _client
          .from('shopping_list_items')
          .update({
            'is_purchased': isPurchased,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', itemId)
          .select()
          .single();
      return _parseItem(
        Map<String, dynamic>.from(row),
        householdId: householdId,
      );
    } on sb.PostgrestException catch (e) {
      throw ShoppingFailure(e.message);
    }
  }

  @override
  Future<ShoppingItemModel> updateShoppingItem({
    required String householdId,
    required String itemId,
    required CreateShoppingItemInput input,
  }) async {
    try {
      final row = await _client
          .from('shopping_list_items')
          .update({
            'item_name': input.itemName,
            'quantity': input.quantity,
            'category': input.category,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', itemId)
          .select()
          .single();
      return _parseItem(
        Map<String, dynamic>.from(row),
        householdId: householdId,
      );
    } on sb.PostgrestException catch (e) {
      throw ShoppingFailure(e.message);
    }
  }

  @override
  Future<void> deleteShoppingItem({
    required String householdId,
    required String itemId,
  }) async {
    try {
      await _client.from('shopping_list_items').delete().eq('id', itemId);
    } on sb.PostgrestException catch (e) {
      throw ShoppingFailure(e.message);
    }
  }

  static ShoppingListModel _parseList(Map<String, dynamic> map) {
    final createdAtRaw = map['created_at'] as String?;
    final updatedAtRaw = map['updated_at'] as String?;
    return ShoppingListModel(
      id: map['id'] as String,
      householdId: (map['household_id'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      description: map['description'] as String?,
      isArchived: (map['is_archived'] as bool?) ?? false,
      createdAt: createdAtRaw != null ? DateTime.tryParse(createdAtRaw) : null,
      updatedAt: updatedAtRaw != null ? DateTime.tryParse(updatedAtRaw) : null,
    );
  }

  static ShoppingItemModel _parseItem(
    Map<String, dynamic> map, {
    required String householdId,
  }) {
    final createdAtRaw = map['created_at'] as String?;
    final updatedAtRaw = map['updated_at'] as String?;
    return ShoppingItemModel(
      id: map['id'] as String,
      listId: (map['list_id'] ?? '') as String,
      householdId: householdId,
      addedBy: map['added_by'] as String?,
      itemName: (map['item_name'] ?? '') as String,
      quantity: map['quantity'] as String?,
      category: map['category'] as String?,
      isPurchased: (map['is_purchased'] as bool?) ?? false,
      createdAt: createdAtRaw != null ? DateTime.tryParse(createdAtRaw) : null,
      updatedAt: updatedAtRaw != null ? DateTime.tryParse(updatedAtRaw) : null,
    );
  }
}
