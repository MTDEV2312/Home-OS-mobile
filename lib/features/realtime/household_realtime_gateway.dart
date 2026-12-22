import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Logical app modules that can be refreshed from realtime database events.
enum RealtimeModule {
  dashboard,
  tasks,
  shopping,
  expenses,
  inventory,
  maintenance,
  documents,
  reports,
  notifications,
}

/// Tables filtered directly by `household_id=eq.<id>` in Supabase Realtime.
const List<String> householdScopedRealtimeTables = [
  'tasks',
  'shopping_lists',
  'expenses',
  'budgets',
  'expense_categories',
  'inventory_items',
  'inventory_categories',
  'assets',
  'household_documents',
];

/// Child tables without a direct `household_id` column that still require updates.
const List<String> unscopedChildRealtimeTables = [
  'shopping_list_items',
  'maintenance_logs',
];

/// Minimal database change notification emitted for a household subscription.
class HouseholdRealtimeEvent {
  const HouseholdRealtimeEvent({
    required this.householdId,
    required this.table,
  });

  final String householdId;
  final String table;
}

/// Maps a Supabase table name to the set of app modules affected by a change.
Set<RealtimeModule> affectedModulesForRealtimeTable(String table) {
  return switch (table) {
    'tasks' => const {
      RealtimeModule.dashboard,
      RealtimeModule.tasks,
      RealtimeModule.reports,
    },
    'shopping_lists' || 'shopping_list_items' => const {
      RealtimeModule.shopping,
      RealtimeModule.reports,
    },
    'expenses' || 'budgets' || 'expense_categories' => const {
      RealtimeModule.dashboard,
      RealtimeModule.expenses,
      RealtimeModule.reports,
    },
    'inventory_items' || 'inventory_categories' => const {
      RealtimeModule.inventory,
    },
    'assets' || 'maintenance_logs' => const {
      RealtimeModule.maintenance,
      RealtimeModule.notifications,
    },
    'household_documents' => const {RealtimeModule.documents},
    _ => const {},
  };
}

/// Coalesces rapid realtime table events into a single module refresh batch.
class RealtimeBurstDebouncer {
  RealtimeBurstDebouncer({
    required this.delay,
    required this.onFlush,
  });

  final Duration delay;
  final void Function(Set<RealtimeModule> modules) onFlush;

  Timer? _timer;
  final Set<RealtimeModule> _pending = {};
  bool _disposed = false;

  /// Queues the modules affected by [table] for the next debounced flush.
  void addTable(String table) {
    if (_disposed) return;
    final affected = affectedModulesForRealtimeTable(table);
    if (affected.isEmpty) return;

    _pending.addAll(affected);
    _timer?.cancel();
    _timer = Timer(delay, () {
      if (_disposed || _pending.isEmpty) return;
      final batch = Set<RealtimeModule>.of(_pending);
      _pending.clear();
      onFlush(batch);
    });
  }

  /// Drops any queued modules and cancels the pending flush timer.
  void clear() {
    _timer?.cancel();
    _timer = null;
    _pending.clear();
  }

  /// Cancels any pending flush and ignores future events.
  void dispose() {
    _disposed = true;
    clear();
  }
}

/// Contract for subscribing to live database changes scoped to a household.
abstract interface class HouseholdRealtimeGateway {
  Stream<HouseholdRealtimeEvent> watchHousehold(String householdId);
}

/// No-op [HouseholdRealtimeGateway] used as the default in offline/test setups.
class EmptyHouseholdRealtimeGateway implements HouseholdRealtimeGateway {
  const EmptyHouseholdRealtimeGateway();

  @override
  Stream<HouseholdRealtimeEvent> watchHousehold(String householdId) {
    return const Stream.empty();
  }
}

/// Provides the active [HouseholdRealtimeGateway] implementation.
final householdRealtimeGatewayProvider = Provider<HouseholdRealtimeGateway>(
  (ref) => const EmptyHouseholdRealtimeGateway(),
);

/// Debounce window used to coalesce bursts of realtime events per household.
final realtimeDebounceDurationProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 250),
);
