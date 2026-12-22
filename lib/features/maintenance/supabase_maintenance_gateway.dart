import 'package:home_os_mobile/features/maintenance/maintenance_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Supabase-backed implementation of [MaintenanceGateway].
class SupabaseMaintenanceGateway implements MaintenanceGateway {
  const SupabaseMaintenanceGateway(this._client);

  final sb.SupabaseClient _client;

  @override
  Future<MaintenanceData> getMaintenanceData(String householdId) async {
    final results = await Future.wait([
      _client
          .from('assets')
          .select('*')
          .eq('household_id', householdId)
          .order('name', ascending: true),
      _client
          .from('maintenance_logs')
          .select('*, assets!inner(household_id)')
          .eq('assets.household_id', householdId)
          .order('service_date', ascending: false),
    ]);

    final assetRows = results[0] as List<dynamic>;
    final logRows = results[1] as List<dynamic>;

    return MaintenanceData(
      assets: [
        for (final raw in assetRows)
          _parseAsset(Map<String, dynamic>.from(raw as Map)),
      ],
      logs: [
        for (final raw in logRows)
          _parseLog(householdId, Map<String, dynamic>.from(raw as Map)),
      ],
    );
  }

  @override
  Future<AssetModel> createAsset({
    required String householdId,
    required CreateAssetInput input,
  }) async {
    final row = await _client
        .from('assets')
        .insert({
          'household_id': householdId,
          'name': input.name,
          'category': input.category.dbValue,
          'model_number': input.modelNumber,
          'serial_number': input.serialNumber,
          'purchase_date': input.purchaseDate,
          'warranty_expiry': input.warrantyExpiry,
          'location': input.location,
          'created_by': input.createdBy,
        })
        .select()
        .single();
    return _parseAsset(Map<String, dynamic>.from(row));
  }

  @override
  Future<void> deleteAsset({
    required String householdId,
    required String assetId,
  }) async {
    await _client
        .from('assets')
        .delete()
        .eq('household_id', householdId)
        .eq('id', assetId);
  }

  @override
  Future<MaintenanceLogModel> createMaintenanceLog({
    required String householdId,
    required CreateMaintenanceLogInput input,
  }) async {
    final row = await _client
        .from('maintenance_logs')
        .insert({
          'asset_id': input.assetId,
          'task_name': input.taskName,
          'performed_by': input.performedBy,
          'service_date': input.serviceDate,
          'cost': input.cost,
          'notes': input.notes,
          'next_service_date': input.nextServiceDate,
          'created_by': input.createdBy,
        })
        .select()
        .single();
    return _parseLog(householdId, Map<String, dynamic>.from(row));
  }

  @override
  Future<MaintenanceLogModel> updateMaintenanceLog({
    required String householdId,
    required String logId,
    required CreateMaintenanceLogInput input,
  }) async {
    final row = await _client
        .from('maintenance_logs')
        .update({
          'task_name': input.taskName,
          'performed_by': input.performedBy,
          'service_date': input.serviceDate,
          'cost': input.cost,
          'notes': input.notes,
          'next_service_date': input.nextServiceDate,
        })
        .eq('id', logId)
        .select()
        .single();
    return _parseLog(householdId, Map<String, dynamic>.from(row));
  }

  @override
  Future<void> deleteMaintenanceLog({
    required String householdId,
    required String logId,
  }) async {
    await _client.from('maintenance_logs').delete().eq('id', logId);
  }

  static AssetModel _parseAsset(Map<String, dynamic> map) {
    final createdAtRaw = map['created_at'] as String?;
    final updatedAtRaw = map['updated_at'] as String?;
    return AssetModel(
      id: map['id'] as String,
      householdId: (map['household_id'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      category: AssetCategory.fromDbValue(map['category'] as String?),
      modelNumber: map['model_number'] as String?,
      serialNumber: map['serial_number'] as String?,
      purchaseDate: map['purchase_date'] as String?,
      warrantyExpiry: map['warranty_expiry'] as String?,
      location: map['location'] as String?,
      manualUrl: map['manual_url'] as String?,
      createdBy: map['created_by'] as String?,
      createdAt: createdAtRaw != null ? DateTime.tryParse(createdAtRaw) : null,
      updatedAt: updatedAtRaw != null ? DateTime.tryParse(updatedAtRaw) : null,
    );
  }

  static MaintenanceLogModel _parseLog(
    String householdId,
    Map<String, dynamic> map,
  ) {
    final createdAtRaw = map['created_at'] as String?;
    return MaintenanceLogModel(
      id: map['id'] as String,
      assetId: (map['asset_id'] ?? '') as String,
      householdId: householdId,
      taskName: (map['task_name'] ?? '') as String,
      performedBy: map['performed_by'] as String?,
      serviceDate: map['service_date'] as String?,
      cost: (map['cost'] as num?)?.toDouble(),
      notes: map['notes'] as String?,
      nextServiceDate: map['next_service_date'] as String?,
      createdBy: map['created_by'] as String?,
      createdAt: createdAtRaw != null ? DateTime.tryParse(createdAtRaw) : null,
    );
  }
}
