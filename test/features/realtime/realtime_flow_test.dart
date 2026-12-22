import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/documents/document_gateway.dart';
import 'package:home_os_mobile/features/expenses/expense_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/inventory/inventory_gateway.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_gateway.dart';
import 'package:home_os_mobile/features/notifications/notifications_store.dart';
import 'package:home_os_mobile/features/realtime/household_realtime_gateway.dart';
import 'package:home_os_mobile/features/shopping/shopping_gateway.dart';
import 'package:home_os_mobile/features/tasks/task_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';

class FakeHouseholdRealtimeGateway implements HouseholdRealtimeGateway {
  final Map<String, StreamController<HouseholdRealtimeEvent>> _channels = {};
  final List<String> subscribeCalls = [];
  final List<String> unsubscribeCalls = [];
  final Set<String> activeHouseholdIds = {};

  @override
  Stream<HouseholdRealtimeEvent> watchHousehold(String householdId) {
    late final StreamController<HouseholdRealtimeEvent> controller;
    controller = StreamController<HouseholdRealtimeEvent>(
      onListen: () {
        _channels[householdId]?.close();
        _channels[householdId] = controller;
        subscribeCalls.add(householdId);
        activeHouseholdIds.add(householdId);
      },
      onCancel: () {
        if (identical(_channels[householdId], controller)) {
          _channels.remove(householdId);
        }
        activeHouseholdIds.remove(householdId);
        unsubscribeCalls.add(householdId);
      },
    );
    return controller.stream;
  }

  void emit(String householdId, String table) {
    emitRaw(
      householdId,
      HouseholdRealtimeEvent(householdId: householdId, table: table),
    );
  }

  void emitRaw(String channelHouseholdId, HouseholdRealtimeEvent event) {
    final controller = _channels[channelHouseholdId];
    if (controller == null || controller.isClosed) return;
    controller.add(event);
  }

  void dispose() {
    for (final controller in _channels.values) {
      controller.close();
    }
    _channels.clear();
    activeHouseholdIds.clear();
  }
}

class FakeConnectivityMonitor implements ConnectivityMonitor {
  FakeConnectivityMonitor({this.online = true});

  bool online;
  final _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onStatusChange => _controller.stream;

  void setOnline(bool value) {
    online = value;
    _controller.add(value);
  }

  void dispose() {
    _controller.close();
  }
}

class FakeDashboardGateway implements DashboardGateway {
  final Map<String, DashboardSnapshot> snapshots = {};
  final List<String> fetchCalls = [];

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    fetchCalls.add(householdId);
    return snapshots[householdId] ?? const DashboardSnapshot();
  }
}

class FakeTaskGateway extends EmptyTaskGateway {
  final Map<String, List<HouseholdTask>> tasksByHousehold = {};

  @override
  Future<List<HouseholdTask>> getTasks(String householdId) async {
    return List.of(tasksByHousehold[householdId] ?? const []);
  }
}

class FakeShoppingGateway extends EmptyShoppingGateway {
  final Map<String, ShoppingData> dataByHousehold = {};

  @override
  Future<ShoppingData> getShoppingData(String householdId) async {
    return dataByHousehold[householdId] ?? const ShoppingData();
  }
}

class FakeExpenseGateway extends EmptyExpenseGateway {
  final Map<String, ExpensesData> dataByHousehold = {};

  @override
  Future<ExpensesData> getExpensesData(String householdId) async {
    return dataByHousehold[householdId] ?? const ExpensesData();
  }
}

class FakeInventoryGateway extends EmptyInventoryGateway {
  final Map<String, InventoryData> dataByHousehold = {};

  @override
  Future<InventoryData> getInventoryData(String householdId) async {
    return dataByHousehold[householdId] ?? const InventoryData();
  }
}

class FakeMaintenanceGateway extends EmptyMaintenanceGateway {
  final Map<String, MaintenanceData> dataByHousehold = {};

  @override
  Future<MaintenanceData> getMaintenanceData(String householdId) async {
    return dataByHousehold[householdId] ?? const MaintenanceData();
  }
}

class FakeDocumentGateway implements DocumentGateway {
  final Map<String, List<DocumentModel>> docsByHousehold = {};

  @override
  Future<List<DocumentModel>> listDocuments(String householdId) async {
    return List.of(docsByHousehold[householdId] ?? const []);
  }

  @override
  Future<DocumentModel> uploadDocument({
    required String householdId,
    required UploadDocumentInput input,
  }) => throw UnimplementedError();

  @override
  Future<Uint8List> downloadDocument(String fileKey) =>
      throw UnimplementedError();

  @override
  Future<DocumentModel> updateDocument({
    required String householdId,
    required String documentId,
    required UpdateDocumentInput input,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteDocument({
    required String householdId,
    required String documentId,
    required String fileKey,
  }) => throw UnimplementedError();
}

void main() {
  testWidgets(
    'refreshes dashboard, notifications badge, and operational modules live when remote events arrive for the active household',
    (tester) async {
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final connectivityMonitor = FakeConnectivityMonitor(online: true);
      final realtimeGateway = FakeHouseholdRealtimeGateway();
      final dashboardGateway = FakeDashboardGateway();
      final taskGateway = FakeTaskGateway();
      final shoppingGateway = FakeShoppingGateway();
      final expenseGateway = FakeExpenseGateway();
      final inventoryGateway = FakeInventoryGateway();
      final maintenanceGateway = FakeMaintenanceGateway();
      final documentGateway = FakeDocumentGateway();
      final notificationsStore = InMemoryNotificationsStore();

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivityMonitor.dispose);
      addTearDown(realtimeGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 6, 15)),
            realtimeDebounceDurationProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
            householdRealtimeGatewayProvider.overrideWithValue(realtimeGateway),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            connectivityMonitorProvider.overrideWithValue(connectivityMonitor),
            notificationsStoreProvider.overrideWithValue(notificationsStore),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
            taskGatewayProvider.overrideWithValue(taskGateway),
            shoppingGatewayProvider.overrideWithValue(shoppingGateway),
            expenseGatewayProvider.overrideWithValue(expenseGateway),
            inventoryGatewayProvider.overrideWithValue(inventoryGateway),
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            documentGatewayProvider.overrideWithValue(documentGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> pumpRealtime() async {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
      }

      // Dashboard + Notifications live update from remote events
      expect(find.text('Llamar plomero'), findsNothing);
      expect(
        find.byKey(const Key('notifications_unread_badge')),
        findsNothing,
      );

      dashboardGateway.snapshots['hh-1'] = const DashboardSnapshot(
        tasks: [
          DashboardTask(
            id: 't-remote',
            householdId: 'hh-1',
            title: 'Llamar plomero',
            priority: 'HIGH',
            status: 'PENDING',
            dueDate: '2026-06-10',
          ),
        ],
      );
      maintenanceGateway.dataByHousehold['hh-1'] = const MaintenanceData(
        assets: [
          AssetModel(
            id: 'a-remote',
            householdId: 'hh-1',
            name: 'Aire acondicionado',
            category: AssetCategory.hvac,
          ),
        ],
        logs: [
          MaintenanceLogModel(
            id: 'log-remote',
            assetId: 'a-remote',
            householdId: 'hh-1',
            taskName: 'Limpieza filtros',
            serviceDate: '2026-01-01',
            nextServiceDate: '2026-06-01',
          ),
        ],
      );

      realtimeGateway.emit('hh-1', 'tasks');
      realtimeGateway.emit('hh-1', 'assets');
      await pumpRealtime();

      expect(find.text('Llamar plomero'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('notifications_unread_badge')))
            .data,
        '2',
      );

      // Tasks live update
      await tester.ensureVisible(find.byKey(const Key('open_tasks_button')));
      await tester.tap(find.byKey(const Key('open_tasks_button')));
      await tester.pumpAndSettle();
      expect(find.text('Cambiar filtro'), findsNothing);

      taskGateway.tasksByHousehold['hh-1'] = const [
        HouseholdTask(
          id: 't-2',
          householdId: 'hh-1',
          title: 'Cambiar filtro',
          dueDate: '2026-06-15',
        ),
      ];
      realtimeGateway.emit('hh-1', 'tasks');
      await pumpRealtime();
      expect(find.text('Cambiar filtro'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      // Shopping live update
      await tester.ensureVisible(find.byKey(const Key('open_shopping_button')));
      await tester.tap(find.byKey(const Key('open_shopping_button')));
      await tester.pumpAndSettle();
      expect(find.text('Ferretería'), findsNothing);

      shoppingGateway.dataByHousehold['hh-1'] = const ShoppingData(
        lists: [
          ShoppingListModel(
            id: 'sl-1',
            householdId: 'hh-1',
            name: 'Ferretería',
          ),
        ],
        items: [
          ShoppingItemModel(
            id: 'si-1',
            listId: 'sl-1',
            householdId: 'hh-1',
            itemName: 'Tornillos',
          ),
        ],
      );
      realtimeGateway.emit('hh-1', 'shopping_list_items');
      await pumpRealtime();
      expect(find.text('Ferretería'), findsOneWidget);
      expect(find.text('Tornillos'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      // Expenses live update
      await tester.ensureVisible(find.byKey(const Key('open_expenses_button')));
      await tester.tap(find.byKey(const Key('open_expenses_button')));
      await tester.pumpAndSettle();
      expect(find.text('Gas'), findsNothing);

      expenseGateway.dataByHousehold['hh-1'] = const ExpensesData(
        expenses: [
          ExpenseModel(
            id: 'e-1',
            householdId: 'hh-1',
            description: 'Gas',
            amount: 350,
            date: '2026-06-12',
          ),
        ],
      );
      realtimeGateway.emit('hh-1', 'expenses');
      await pumpRealtime();
      expect(find.text('Gas'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      // Inventory live update
      await tester.ensureVisible(
        find.byKey(const Key('open_inventory_button')),
      );
      await tester.tap(find.byKey(const Key('open_inventory_button')));
      await tester.pumpAndSettle();
      expect(find.text('Detergente'), findsNothing);

      inventoryGateway.dataByHousehold['hh-1'] = const InventoryData(
        items: [
          InventoryItemModel(
            id: 'inv-1',
            householdId: 'hh-1',
            name: 'Detergente',
            currentQuantity: 2,
            unit: 'unidades',
            minimumThreshold: 1,
          ),
        ],
      );
      realtimeGateway.emit('hh-1', 'inventory_items');
      await pumpRealtime();
      expect(find.text('Detergente'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      // Maintenance live update
      await tester.ensureVisible(
        find.byKey(const Key('open_maintenance_button')),
      );
      await tester.tap(find.byKey(const Key('open_maintenance_button')));
      await tester.pumpAndSettle();
      expect(find.text('Bomba de agua'), findsNothing);

      maintenanceGateway.dataByHousehold['hh-1'] = const MaintenanceData(
        assets: [
          AssetModel(
            id: 'a-remote',
            householdId: 'hh-1',
            name: 'Aire acondicionado',
            category: AssetCategory.hvac,
          ),
          AssetModel(
            id: 'a-2',
            householdId: 'hh-1',
            name: 'Bomba de agua',
            category: AssetCategory.plumbing,
          ),
        ],
      );
      realtimeGateway.emit('hh-1', 'maintenance_logs');
      await pumpRealtime();
      expect(find.text('Bomba de agua'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      // Documents live update
      await tester.ensureVisible(
        find.byKey(const Key('open_documents_button')),
      );
      await tester.tap(find.byKey(const Key('open_documents_button')));
      await tester.pumpAndSettle();
      expect(find.text('Póliza hogar'), findsNothing);

      documentGateway.docsByHousehold['hh-1'] = const [
        DocumentModel(
          id: 'doc-1',
          householdId: 'hh-1',
          title: 'Póliza hogar',
          category: DocumentCategory.contract,
          fileUrl: 'https://example.invalid/poliza.pdf',
          fileKey: 'hh-1/poliza.pdf',
        ),
      ];
      realtimeGateway.emit('hh-1', 'household_documents');
      await pumpRealtime();
      expect(find.text('Póliza hogar'), findsOneWidget);
    },
  );

  testWidgets(
    'switches realtime subscription on household change, ignores stale events from previous household, and unsubscribes on logout',
    (tester) async {
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
          UserHousehold(
            household: Household(
              id: 'hh-2',
              name: 'Depto Sur',
              inviteCode: 'SUR456',
              ownerId: 'user-2',
            ),
            role: HouseholdRole.member,
          ),
        ],
      );
      final connectivityMonitor = FakeConnectivityMonitor(online: true);
      final realtimeGateway = FakeHouseholdRealtimeGateway();
      final dashboardGateway = FakeDashboardGateway();

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivityMonitor.dispose);
      addTearDown(realtimeGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 6, 15)),
            realtimeDebounceDurationProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
            householdRealtimeGatewayProvider.overrideWithValue(realtimeGateway),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            connectivityMonitorProvider.overrideWithValue(connectivityMonitor),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(realtimeGateway.activeHouseholdIds, {'hh-1'});
      expect(realtimeGateway.subscribeCalls, ['hh-1']);

      // Switch to hh-2
      await tester.tap(find.byKey(const Key('household_switcher_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('household_option_hh-2')));
      await tester.pumpAndSettle();

      expect(realtimeGateway.unsubscribeCalls, ['hh-1']);
      expect(realtimeGateway.activeHouseholdIds, {'hh-2'});
      expect(realtimeGateway.subscribeCalls, ['hh-1', 'hh-2']);

      final hh2FetchesBefore = dashboardGateway.fetchCalls
          .where((id) => id == 'hh-2')
          .length;

      // Emit stale events referencing hh-1 (both on old channel and mismatched on active channel)
      dashboardGateway.snapshots['hh-1'] = const DashboardSnapshot(
        tasks: [
          DashboardTask(
            id: 't-old',
            householdId: 'hh-1',
            title: 'Tarea vieja hogar 1',
            priority: 'MEDIUM',
            status: 'PENDING',
            dueDate: '2026-06-15',
          ),
        ],
      );
      realtimeGateway.emit('hh-1', 'tasks');
      realtimeGateway.emitRaw(
        'hh-2',
        const HouseholdRealtimeEvent(householdId: 'hh-1', table: 'tasks'),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.text('Tarea vieja hogar 1'), findsNothing);
      expect(
        dashboardGateway.fetchCalls.where((id) => id == 'hh-2').length,
        hh2FetchesBefore,
      );

      // Emit valid event for hh-2
      dashboardGateway.snapshots['hh-2'] = const DashboardSnapshot(
        tasks: [
          DashboardTask(
            id: 't-new',
            householdId: 'hh-2',
            title: 'Tarea nueva hogar 2',
            priority: 'HIGH',
            status: 'PENDING',
            dueDate: '2026-06-15',
          ),
        ],
      );
      realtimeGateway.emit('hh-2', 'tasks');
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.text('Tarea nueva hogar 2'), findsOneWidget);

      // Logout closes active realtime subscription
      await tester.tap(find.byKey(const Key('logout_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login_submit_button')), findsOneWidget);
      expect(realtimeGateway.activeHouseholdIds, isEmpty);
      expect(realtimeGateway.unsubscribeCalls, ['hh-1', 'hh-2']);
    },
  );

  testWidgets(
    'pauses realtime subscription while offline preserving cached data and resubscribes once on reconnect without duplicating events',
    (tester) async {
      final db = AppDatabase.inMemory();
      final authGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-1',
          email: 'ana@test.invalid',
          name: 'Ana Terán',
        ),
      );
      final householdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.owner,
          ),
        ],
      );
      final connectivityMonitor = FakeConnectivityMonitor(online: true);
      final realtimeGateway = FakeHouseholdRealtimeGateway();
      final dashboardGateway = FakeDashboardGateway()
        ..snapshots['hh-1'] = const DashboardSnapshot(
          tasks: [
            DashboardTask(
              id: 't-1',
              householdId: 'hh-1',
              title: 'Revisar caldera',
              priority: 'MEDIUM',
              status: 'PENDING',
              dueDate: '2026-06-15',
            ),
          ],
        );

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivityMonitor.dispose);
      addTearDown(realtimeGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 6, 15)),
            realtimeDebounceDurationProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
            householdRealtimeGatewayProvider.overrideWithValue(realtimeGateway),
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            connectivityMonitorProvider.overrideWithValue(connectivityMonitor),
            dashboardGatewayProvider.overrideWithValue(dashboardGateway),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Revisar caldera'), findsOneWidget);
      expect(realtimeGateway.activeHouseholdIds, {'hh-1'});
      expect(realtimeGateway.subscribeCalls, ['hh-1']);

      // Drop connectivity: subscription closes and cached data remains visible
      connectivityMonitor.setOnline(false);
      await tester.pumpAndSettle();

      expect(realtimeGateway.activeHouseholdIds, isEmpty);
      expect(realtimeGateway.unsubscribeCalls, ['hh-1']);
      expect(find.text('Revisar caldera'), findsOneWidget);

      final fetchesWhileOffline = dashboardGateway.fetchCalls.length;
      realtimeGateway.emit('hh-1', 'tasks');
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(dashboardGateway.fetchCalls.length, fetchesWhileOffline);

      // Reconnect with duplicate true signals: resubscribes only once
      connectivityMonitor.setOnline(true);
      connectivityMonitor.setOnline(true);
      await tester.pumpAndSettle();

      expect(realtimeGateway.activeHouseholdIds, {'hh-1'});
      expect(realtimeGateway.subscribeCalls, ['hh-1', 'hh-1']);

      final fetchesAfterReconnect = dashboardGateway.fetchCalls.length;
      dashboardGateway.snapshots['hh-1'] = const DashboardSnapshot(
        tasks: [
          DashboardTask(
            id: 't-1',
            householdId: 'hh-1',
            title: 'Revisar caldera',
            priority: 'MEDIUM',
            status: 'PENDING',
            dueDate: '2026-06-15',
          ),
          DashboardTask(
            id: 't-2',
            householdId: 'hh-1',
            title: 'Comprar pintura',
            priority: 'HIGH',
            status: 'PENDING',
            dueDate: '2026-06-15',
          ),
        ],
      );
      realtimeGateway.emit('hh-1', 'tasks');
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.text('Comprar pintura'), findsOneWidget);
      expect(dashboardGateway.fetchCalls.length, fetchesAfterReconnect + 1);
    },
  );
}
