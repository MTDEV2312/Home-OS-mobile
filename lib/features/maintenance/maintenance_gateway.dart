import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Maintenance operation error with a user-facing message.
class MaintenanceFailure implements Exception {
  const MaintenanceFailure(this.message);

  final String message;
}

/// Asset categories mirrored from HomeOS web `AssetCategory`.
enum AssetCategory {
  appliance('APPLIANCE', 'Electrodomésticos'),
  hvac('HVAC', 'Climatización'),
  plumbing('PLUMBING', 'Plomería'),
  electrical('ELECTRICAL', 'Eléctrico'),
  vehicle('VEHICLE', 'Vehículo'),
  structure('STRUCTURE', 'Estructura'),
  other('OTHER', 'Otros');

  const AssetCategory(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static AssetCategory fromDbValue(String? value) {
    final normalized = value?.trim().toUpperCase();
    for (final category in AssetCategory.values) {
      if (category.dbValue == normalized) return category;
    }
    return AssetCategory.other;
  }

  static AssetCategory fromLabel(String? label) {
    final normalized = label?.trim().toLowerCase();
    for (final category in AssetCategory.values) {
      if (category.label.toLowerCase() == normalized) return category;
    }
    return AssetCategory.other;
  }
}

/// Derived maintenance schedule status for an asset.
enum MaintenanceStatus {
  ok('Al día'),
  upcoming('Próximo'),
  overdue('Atrasado');

  const MaintenanceStatus(this.label);

  final String label;
}

const Object _unset = Object();

/// Maintenance asset entity mirrored from Supabase `assets` table.
class AssetModel {
  const AssetModel({
    required this.id,
    required this.householdId,
    required this.name,
    required this.category,
    this.modelNumber,
    this.serialNumber,
    this.purchaseDate,
    this.warrantyExpiry,
    this.location,
    this.manualUrl,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String householdId;
  final String name;
  final AssetCategory category;
  final String? modelNumber;
  final String? serialNumber;
  final String? purchaseDate;
  final String? warrantyExpiry;
  final String? location;
  final String? manualUrl;
  final String? createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  AssetModel copyWith({
    String? id,
    String? name,
    AssetCategory? category,
    Object? modelNumber = _unset,
    Object? serialNumber = _unset,
    Object? purchaseDate = _unset,
    Object? warrantyExpiry = _unset,
    Object? location = _unset,
    Object? manualUrl = _unset,
    Object? createdBy = _unset,
    Object? createdAt = _unset,
    Object? updatedAt = _unset,
  }) {
    return AssetModel(
      id: id ?? this.id,
      householdId: householdId,
      name: name ?? this.name,
      category: category ?? this.category,
      modelNumber: identical(modelNumber, _unset)
          ? this.modelNumber
          : modelNumber as String?,
      serialNumber: identical(serialNumber, _unset)
          ? this.serialNumber
          : serialNumber as String?,
      purchaseDate: identical(purchaseDate, _unset)
          ? this.purchaseDate
          : purchaseDate as String?,
      warrantyExpiry: identical(warrantyExpiry, _unset)
          ? this.warrantyExpiry
          : warrantyExpiry as String?,
      location: identical(location, _unset)
          ? this.location
          : location as String?,
      manualUrl: identical(manualUrl, _unset)
          ? this.manualUrl
          : manualUrl as String?,
      createdBy: identical(createdBy, _unset)
          ? this.createdBy
          : createdBy as String?,
      createdAt: identical(createdAt, _unset)
          ? this.createdAt
          : createdAt as DateTime?,
      updatedAt: identical(updatedAt, _unset)
          ? this.updatedAt
          : updatedAt as DateTime?,
    );
  }
}

/// Maintenance log entity mirrored from Supabase `maintenance_logs` table.
class MaintenanceLogModel {
  const MaintenanceLogModel({
    required this.id,
    required this.assetId,
    required this.householdId,
    required this.taskName,
    this.performedBy,
    this.serviceDate,
    this.cost,
    this.notes,
    this.nextServiceDate,
    this.createdBy,
    this.createdAt,
  });

  final String id;
  final String assetId;
  final String householdId;
  final String taskName;
  final String? performedBy;
  final String? serviceDate;
  final double? cost;
  final String? notes;
  final String? nextServiceDate;
  final String? createdBy;
  final DateTime? createdAt;

  MaintenanceLogModel copyWith({
    String? id,
    String? assetId,
    String? taskName,
    Object? performedBy = _unset,
    Object? serviceDate = _unset,
    Object? cost = _unset,
    Object? notes = _unset,
    Object? nextServiceDate = _unset,
    Object? createdBy = _unset,
    Object? createdAt = _unset,
  }) {
    return MaintenanceLogModel(
      id: id ?? this.id,
      assetId: assetId ?? this.assetId,
      householdId: householdId,
      taskName: taskName ?? this.taskName,
      performedBy: identical(performedBy, _unset)
          ? this.performedBy
          : performedBy as String?,
      serviceDate: identical(serviceDate, _unset)
          ? this.serviceDate
          : serviceDate as String?,
      cost: identical(cost, _unset) ? this.cost : cost as double?,
      notes: identical(notes, _unset) ? this.notes : notes as String?,
      nextServiceDate: identical(nextServiceDate, _unset)
          ? this.nextServiceDate
          : nextServiceDate as String?,
      createdBy: identical(createdBy, _unset)
          ? this.createdBy
          : createdBy as String?,
      createdAt: identical(createdAt, _unset)
          ? this.createdAt
          : createdAt as DateTime?,
    );
  }
}

/// Computed maintenance status and service dates for an asset.
class AssetMaintenanceSummary {
  const AssetMaintenanceSummary({
    required this.status,
    this.lastServiceDate,
    this.nextServiceDate,
  });

  final MaintenanceStatus status;
  final String? lastServiceDate;
  final String? nextServiceDate;
}

String? _dateOnly(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  return trimmed.split('T').first;
}

String _isoDate(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Adds [monthsToAdd] calendar months to an ISO `YYYY-MM-DD` date string,
/// clamping the day to the target month's length.
String addMonthsToIsoDate(String baseDateIso, int monthsToAdd) {
  final clean = baseDateIso.trim().split('T').first;
  final parts = clean.split('-');
  if (parts.length != 3) return '';
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null) return '';
  final totalMonths = (month - 1) + monthsToAdd;
  var targetYear = year + (totalMonths ~/ 12);
  var targetMonth = totalMonths % 12;
  if (targetMonth < 0) {
    targetMonth += 12;
    targetYear -= 1;
  }
  final daysInTargetMonth = DateTime(targetYear, targetMonth + 2, 0).day;
  final targetDay = day <= daysInTargetMonth ? day : daysInTargetMonth;
  return _isoDate(DateTime(targetYear, targetMonth + 1, targetDay));
}

/// Computes reactive maintenance status matching HomeOS web rules:
/// a `nextServiceDate` is active only when no subsequent service occurred on or
/// after that date. Overdue if `< today`, upcoming if `<= today + 30 days`.
AssetMaintenanceSummary computeAssetMaintenanceSummary({
  required List<MaintenanceLogModel> assetLogs,
  required DateTime referenceDate,
}) {
  if (assetLogs.isEmpty) {
    return const AssetMaintenanceSummary(status: MaintenanceStatus.ok);
  }

  final sortedDesc = List<MaintenanceLogModel>.of(assetLogs)
    ..sort((a, b) {
      final dateA =
          _dateOnly(a.serviceDate) ?? a.createdAt?.toIso8601String() ?? '';
      final dateB =
          _dateOnly(b.serviceDate) ?? b.createdAt?.toIso8601String() ?? '';
      return dateB.compareTo(dateA);
    });

  String? lastServiceDate;
  for (final log in sortedDesc) {
    final serviceDate = _dateOnly(log.serviceDate);
    if (serviceDate != null) {
      lastServiceDate = serviceDate;
      break;
    }
  }

  final activeNextDates = <String>[];
  for (final log in sortedDesc) {
    final targetNext = _dateOnly(log.nextServiceDate);
    if (targetNext == null) continue;
    final hasSubsequent = sortedDesc.any((other) {
      final otherDate = _dateOnly(other.serviceDate);
      return otherDate != null && otherDate.compareTo(targetNext) >= 0;
    });
    if (!hasSubsequent) {
      activeNextDates.add(targetNext);
    }
  }

  if (activeNextDates.isEmpty) {
    return AssetMaintenanceSummary(
      status: MaintenanceStatus.ok,
      lastServiceDate: lastServiceDate,
    );
  }

  activeNextDates.sort();
  final todayStr = _isoDate(referenceDate);
  final in30DaysStr = _isoDate(
    DateTime(referenceDate.year, referenceDate.month, referenceDate.day + 30),
  );

  for (final next in activeNextDates) {
    if (next.compareTo(todayStr) < 0) {
      return AssetMaintenanceSummary(
        status: MaintenanceStatus.overdue,
        lastServiceDate: lastServiceDate,
        nextServiceDate: next,
      );
    }
  }

  for (final next in activeNextDates) {
    if (next.compareTo(in30DaysStr) <= 0) {
      return AssetMaintenanceSummary(
        status: MaintenanceStatus.upcoming,
        lastServiceDate: lastServiceDate,
        nextServiceDate: next,
      );
    }
  }

  return AssetMaintenanceSummary(
    status: MaintenanceStatus.ok,
    lastServiceDate: lastServiceDate,
    nextServiceDate: activeNextDates.first,
  );
}

/// Input payload for creating a maintenance asset.
class CreateAssetInput {
  const CreateAssetInput({
    required this.name,
    required this.category,
    this.modelNumber,
    this.serialNumber,
    this.purchaseDate,
    this.warrantyExpiry,
    this.location,
    this.createdBy,
  });

  final String name;
  final AssetCategory category;
  final String? modelNumber;
  final String? serialNumber;
  final String? purchaseDate;
  final String? warrantyExpiry;
  final String? location;
  final String? createdBy;
}

/// Input payload for creating a maintenance log entry.
class CreateMaintenanceLogInput {
  const CreateMaintenanceLogInput({
    required this.assetId,
    required this.taskName,
    this.performedBy,
    this.serviceDate,
    this.cost,
    this.notes,
    this.nextServiceDate,
    this.createdBy,
  });

  final String assetId;
  final String taskName;
  final String? performedBy;
  final String? serviceDate;
  final double? cost;
  final String? notes;
  final String? nextServiceDate;
  final String? createdBy;
}

/// Combined maintenance assets and logs payload for a household.
class MaintenanceData {
  const MaintenanceData({this.assets = const [], this.logs = const []});

  final List<AssetModel> assets;
  final List<MaintenanceLogModel> logs;
}

/// Contract for fetching and managing household maintenance records.
abstract class MaintenanceGateway {
  Future<MaintenanceData> getMaintenanceData(String householdId);

  Future<AssetModel> createAsset({
    required String householdId,
    required CreateAssetInput input,
  });

  Future<void> deleteAsset({
    required String householdId,
    required String assetId,
  });

  Future<MaintenanceLogModel> createMaintenanceLog({
    required String householdId,
    required CreateMaintenanceLogInput input,
  });

  Future<MaintenanceLogModel> updateMaintenanceLog({
    required String householdId,
    required String logId,
    required CreateMaintenanceLogInput input,
  });

  Future<void> deleteMaintenanceLog({
    required String householdId,
    required String logId,
  });
}

/// Safe empty gateway default for unrelated widget tests.
class EmptyMaintenanceGateway implements MaintenanceGateway {
  const EmptyMaintenanceGateway();

  @override
  Future<MaintenanceData> getMaintenanceData(String householdId) async {
    return const MaintenanceData();
  }

  @override
  Future<AssetModel> createAsset({
    required String householdId,
    required CreateAssetInput input,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteAsset({
    required String householdId,
    required String assetId,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<MaintenanceLogModel> createMaintenanceLog({
    required String householdId,
    required CreateMaintenanceLogInput input,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<MaintenanceLogModel> updateMaintenanceLog({
    required String householdId,
    required String logId,
    required CreateMaintenanceLogInput input,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteMaintenanceLog({
    required String householdId,
    required String logId,
  }) async {
    throw UnimplementedError();
  }
}

/// Provides the active [MaintenanceGateway] implementation.
final maintenanceGatewayProvider = Provider<MaintenanceGateway>(
  (ref) => const EmptyMaintenanceGateway(),
);
