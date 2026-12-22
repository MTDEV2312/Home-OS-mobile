import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/realtime/household_realtime_gateway.dart';

void main() {
  test(
    'maps household realtime tables to affected modules and coalesces rapid bursts within the debounce window',
    () async {
      expect(affectedModulesForRealtimeTable('tasks'), {
        RealtimeModule.dashboard,
        RealtimeModule.tasks,
        RealtimeModule.reports,
      });
      expect(affectedModulesForRealtimeTable('shopping_lists'), {
        RealtimeModule.shopping,
        RealtimeModule.reports,
      });
      expect(affectedModulesForRealtimeTable('shopping_list_items'), {
        RealtimeModule.shopping,
        RealtimeModule.reports,
      });
      expect(affectedModulesForRealtimeTable('expenses'), {
        RealtimeModule.dashboard,
        RealtimeModule.expenses,
        RealtimeModule.reports,
      });
      expect(affectedModulesForRealtimeTable('budgets'), {
        RealtimeModule.dashboard,
        RealtimeModule.expenses,
        RealtimeModule.reports,
      });
      expect(affectedModulesForRealtimeTable('expense_categories'), {
        RealtimeModule.dashboard,
        RealtimeModule.expenses,
        RealtimeModule.reports,
      });
      expect(affectedModulesForRealtimeTable('inventory_items'), {
        RealtimeModule.inventory,
      });
      expect(affectedModulesForRealtimeTable('inventory_categories'), {
        RealtimeModule.inventory,
      });
      expect(affectedModulesForRealtimeTable('assets'), {
        RealtimeModule.maintenance,
        RealtimeModule.notifications,
      });
      expect(affectedModulesForRealtimeTable('maintenance_logs'), {
        RealtimeModule.maintenance,
        RealtimeModule.notifications,
      });
      expect(affectedModulesForRealtimeTable('household_documents'), {
        RealtimeModule.documents,
      });
      expect(affectedModulesForRealtimeTable('unrelated_table'), isEmpty);

      final flushed = <Set<RealtimeModule>>[];
      final debouncer = RealtimeBurstDebouncer(
        delay: const Duration(milliseconds: 40),
        onFlush: flushed.add,
      );

      debouncer.addTable('unrelated_table');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(flushed, isEmpty);

      debouncer.addTable('tasks');
      debouncer.addTable('tasks');
      debouncer.addTable('expenses');
      debouncer.addTable('shopping_list_items');
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(flushed, [
        {
          RealtimeModule.dashboard,
          RealtimeModule.tasks,
          RealtimeModule.expenses,
          RealtimeModule.shopping,
          RealtimeModule.reports,
        },
      ]);

      debouncer.addTable('household_documents');
      debouncer.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 60));

      expect(flushed, hasLength(1));
    },
  );
}
