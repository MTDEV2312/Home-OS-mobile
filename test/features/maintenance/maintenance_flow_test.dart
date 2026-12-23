import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/maintenance/maintenance_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';
import '../../helpers/navigation_helpers.dart';

class FakeDashboardGateway implements DashboardGateway {
  const FakeDashboardGateway();

  @override
  Future<DashboardSnapshot> fetchDashboard(String householdId) async {
    return const DashboardSnapshot();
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

class FakeMaintenanceGateway implements MaintenanceGateway {
  FakeMaintenanceGateway({
    Map<String, List<AssetModel>> assetsByHousehold = const {},
    Map<String, List<MaintenanceLogModel>> logsByHousehold = const {},
  }) : _assetsByHousehold = {
         for (final e in assetsByHousehold.entries) e.key: List.of(e.value),
       },
       _logsByHousehold = {
         for (final e in logsByHousehold.entries) e.key: List.of(e.value),
       };

  final Map<String, List<AssetModel>> _assetsByHousehold;
  final Map<String, List<MaintenanceLogModel>> _logsByHousehold;
  int createAssetCalls = 0;
  int deleteAssetCalls = 0;
  int createLogCalls = 0;
  int updateLogCalls = 0;
  int deleteLogCalls = 0;

  @override
  Future<MaintenanceData> getMaintenanceData(String householdId) async {
    return MaintenanceData(
      assets: List<AssetModel>.of(_assetsByHousehold[householdId] ?? const []),
      logs: List<MaintenanceLogModel>.of(
        _logsByHousehold[householdId] ?? const [],
      ),
    );
  }

  @override
  Future<AssetModel> createAsset({
    required String householdId,
    required CreateAssetInput input,
  }) async {
    createAssetCalls++;
    final created = AssetModel(
      id: 'srv-asset-$createAssetCalls',
      householdId: householdId,
      name: input.name,
      category: input.category,
      modelNumber: input.modelNumber,
      serialNumber: input.serialNumber,
      purchaseDate: input.purchaseDate,
      warrantyExpiry: input.warrantyExpiry,
      location: input.location,
      createdBy: input.createdBy,
    );
    _assetsByHousehold.putIfAbsent(householdId, () => []).add(created);
    return created;
  }

  @override
  Future<void> deleteAsset({
    required String householdId,
    required String assetId,
  }) async {
    deleteAssetCalls++;
    _assetsByHousehold[householdId]?.removeWhere((a) => a.id == assetId);
    _logsByHousehold[householdId]?.removeWhere((l) => l.assetId == assetId);
  }

  @override
  Future<MaintenanceLogModel> createMaintenanceLog({
    required String householdId,
    required CreateMaintenanceLogInput input,
  }) async {
    createLogCalls++;
    final created = MaintenanceLogModel(
      id: 'srv-log-$createLogCalls',
      assetId: input.assetId,
      householdId: householdId,
      taskName: input.taskName,
      performedBy: input.performedBy,
      serviceDate: input.serviceDate,
      cost: input.cost,
      notes: input.notes,
      nextServiceDate: input.nextServiceDate,
      createdBy: input.createdBy,
    );
    _logsByHousehold.putIfAbsent(householdId, () => []).insert(0, created);
    return created;
  }

  @override
  Future<MaintenanceLogModel> updateMaintenanceLog({
    required String householdId,
    required String logId,
    required CreateMaintenanceLogInput input,
  }) async {
    updateLogCalls++;
    final logs = _logsByHousehold.putIfAbsent(householdId, () => []);
    final index = logs.indexWhere((l) => l.id == logId);
    final existing = logs[index];
    final updated = MaintenanceLogModel(
      id: existing.id,
      assetId: existing.assetId,
      householdId: householdId,
      taskName: input.taskName,
      performedBy: input.performedBy,
      serviceDate: input.serviceDate,
      cost: input.cost,
      notes: input.notes,
      nextServiceDate: input.nextServiceDate,
      createdBy: existing.createdBy,
      createdAt: existing.createdAt,
    );
    logs[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteMaintenanceLog({
    required String householdId,
    required String logId,
  }) async {
    deleteLogCalls++;
    _logsByHousehold[householdId]?.removeWhere((l) => l.id == logId);
  }

  void removeAssetExternally(String householdId, String assetId) {
    _assetsByHousehold[householdId]?.removeWhere((a) => a.id == assetId);
    _logsByHousehold[householdId]?.removeWhere((l) => l.assetId == assetId);
  }

  void addAssetExternally(AssetModel asset) {
    _assetsByHousehold.putIfAbsent(asset.householdId, () => []).add(asset);
  }
}

void main() {
  testWidgets(
    'navigates to maintenance screen, displays stats, status badges, and refreshes external changes',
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
      final maintenanceGateway = FakeMaintenanceGateway(
        assetsByHousehold: const {
          'hh-1': [
            AssetModel(
              id: 'asset-1',
              householdId: 'hh-1',
              name: 'Heladera',
              category: AssetCategory.appliance,
              modelNumber: 'Samsung RT38',
              location: 'Cocina',
            ),
            AssetModel(
              id: 'asset-2',
              householdId: 'hh-1',
              name: 'Aire acondicionado',
              category: AssetCategory.hvac,
              location: 'Living',
            ),
            AssetModel(
              id: 'asset-3',
              householdId: 'hh-1',
              name: 'Caldera',
              category: AssetCategory.plumbing,
              location: 'Lavadero',
            ),
          ],
        },
        logsByHousehold: const {
          'hh-1': [
            MaintenanceLogModel(
              id: 'log-1a',
              assetId: 'asset-1',
              householdId: 'hh-1',
              taskName: 'Limpieza previa',
              serviceDate: '2026-06-01',
              nextServiceDate: '2026-12-01',
            ),
            MaintenanceLogModel(
              id: 'log-1b',
              assetId: 'asset-1',
              householdId: 'hh-1',
              taskName: 'Revisión general',
              serviceDate: '2026-12-05',
              nextServiceDate: '2027-06-05',
            ),
            MaintenanceLogModel(
              id: 'log-2a',
              assetId: 'asset-2',
              householdId: 'hh-1',
              taskName: 'Limpieza de filtros',
              serviceDate: '2026-07-10',
              nextServiceDate: '2027-01-10',
            ),
            MaintenanceLogModel(
              id: 'log-3a',
              assetId: 'asset-3',
              householdId: 'hh-1',
              taskName: 'Service quemador',
              serviceDate: '2026-01-15',
              nextServiceDate: '2026-12-10',
            ),
          ],
        },
      );
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_maintenance_button');

      expect(find.byKey(const Key('maintenance_screen')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_total')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_upcoming')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_overdue')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_asset-1')),
          matching: find.text('Al día'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_asset-2')),
          matching: find.text('Próximo'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_asset-3')),
          matching: find.text('Atrasado'),
        ),
        findsOneWidget,
      );

      final cachedAssets = await db.getAssetsForHousehold('hh-1');
      final cachedLogs = await db.getMaintenanceLogsForHousehold('hh-1');
      expect(cachedAssets, hasLength(3));
      expect(cachedLogs, hasLength(4));

      // External deletion + manual refresh
      maintenanceGateway.removeAssetExternally('hh-1', 'asset-3');
      await tester.tap(find.byKey(const Key('maintenance_refresh_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('maintenance_asset_asset-3')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_total')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_overdue')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );

      // Navigate back, external addition, reopen
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      maintenanceGateway.addAssetExternally(
        const AssetModel(
          id: 'asset-4',
          householdId: 'hh-1',
          name: 'Lavarropas',
          category: AssetCategory.appliance,
        ),
      );

      await openSecondaryModule(tester, 'open_maintenance_button');

      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_asset-4')),
          matching: find.text('Al día'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_total')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'creates and deletes maintenance assets online with validation and confirmation updating stats and cache',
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
      final maintenanceGateway = FakeMaintenanceGateway(
        assetsByHousehold: const {
          'hh-1': [
            AssetModel(
              id: 'asset-1',
              householdId: 'hh-1',
              name: 'Caldera',
              category: AssetCategory.plumbing,
            ),
          ],
        },
        logsByHousehold: const {
          'hh-1': [
            MaintenanceLogModel(
              id: 'log-1',
              assetId: 'asset-1',
              householdId: 'hh-1',
              taskName: 'Revisión anual',
              nextServiceDate: '2026-12-10',
            ),
          ],
        },
      );
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_maintenance_button');

      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_total')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_upcoming')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_overdue')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      // Validation 1: empty name
      await tester.tap(find.byKey(const Key('new_asset_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('asset_form_error'))).data,
        contains('El nombre del activo es obligatorio'),
      );
      expect(maintenanceGateway.createAssetCalls, 0);

      // Validation 2 & 3: manual typing in purchase and warranty date fields is blocked
      await tester.ensureVisible(find.byKey(const Key('asset_name_field')));
      await tester.enterText(
        find.byKey(const Key('asset_name_field')),
        'Heladera',
      );
      await tester.ensureVisible(
        find.byKey(const Key('asset_purchase_date_field')),
      );
      await tester.enterText(
        find.byKey(const Key('asset_purchase_date_field')),
        '2026-02-30',
      );
      await tester.pumpAndSettle();
      expect(find.text('2026-02-30'), findsNothing);

      await tester.ensureVisible(
        find.byKey(const Key('asset_warranty_date_field')),
      );
      await tester.enterText(
        find.byKey(const Key('asset_warranty_date_field')),
        '2028-13-01',
      );
      await tester.pumpAndSettle();
      expect(find.text('2028-13-01'), findsNothing);
      expect(maintenanceGateway.createAssetCalls, 0);

      // Valid submission
      await tester.ensureVisible(find.byKey(const Key('asset_name_field')));
      await tester.enterText(
        find.byKey(const Key('asset_name_field')),
        'Heladera Samsung',
      );
      await tester.ensureVisible(find.byKey(const Key('asset_brand_field')));
      await tester.enterText(
        find.byKey(const Key('asset_brand_field')),
        'Samsung',
      );
      await tester.ensureVisible(find.byKey(const Key('asset_model_field')));
      await tester.enterText(
        find.byKey(const Key('asset_model_field')),
        'RT38',
      );
      await tester.ensureVisible(find.byKey(const Key('asset_serial_field')));
      await tester.enterText(
        find.byKey(const Key('asset_serial_field')),
        'SN-99',
      );
      await tester.ensureVisible(find.byKey(const Key('asset_location_field')));
      await tester.enterText(
        find.byKey(const Key('asset_location_field')),
        'Cocina',
      );
      await _pickMaintenanceDate(
        tester,
        const Key('asset_purchase_date_field'),
        '10',
      );
      await _pickMaintenanceDate(
        tester,
        const Key('asset_warranty_date_field'),
        '28',
      );
      await tester.ensureVisible(
        find.byKey(const Key('asset_category_dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('asset_category_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Climatización').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('save_asset_button')), findsNothing);
      expect(maintenanceGateway.createAssetCalls, 1);

      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_srv-asset-1')),
          matching: find.text('Heladera Samsung'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_srv-asset-1')),
          matching: find.text('Al día'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_total')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_upcoming')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_overdue')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      var cachedAssets = await db.getAssetsForHousehold('hh-1');
      expect(cachedAssets, hasLength(2));
      final created = cachedAssets.firstWhere((a) => a.id == 'srv-asset-1');
      expect(created.name, 'Heladera Samsung');
      expect(created.category, 'HVAC');
      expect(created.modelNumber, 'Samsung RT38');
      expect(created.serialNumber, 'SN-99');
      expect(created.location, 'Cocina');
      expect(created.purchaseDate, '2026-12-10');
      expect(created.warrantyExpiry, '2026-12-28');
      expect(created.createdBy, 'user-1');

      // Delete asset-1: cancel first, then confirm
      await tester.tap(find.byKey(const Key('maintenance_delete_asset-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cancel_delete_asset_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.deleteAssetCalls, 0);
      expect(find.byKey(const Key('maintenance_asset_asset-1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('maintenance_delete_asset-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_asset_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.deleteAssetCalls, 1);
      expect(find.byKey(const Key('maintenance_asset_asset-1')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_total')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_overdue')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );

      cachedAssets = await db.getAssetsForHousehold('hh-1');
      expect(cachedAssets.map((a) => a.id), ['srv-asset-1']);
      expect(await db.getMaintenanceLogsForHousehold('hh-1'), isEmpty);
    },
  );

  testWidgets(
    'views cached maintenance assets and adds or deletes assets offline with local persistence and pending sync cancellation',
    (tester) async {
      final db = AppDatabase.inMemory();
      await db.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);
      await db.replaceMaintenanceDataForHousehold(
        householdId: 'hh-1',
        assets: [
          CachedAssetsCompanion.insert(
            id: 'asset-1',
            householdId: 'hh-1',
            name: 'Caldera',
            category: 'PLUMBING',
          ),
          CachedAssetsCompanion.insert(
            id: 'asset-2',
            householdId: 'hh-1',
            name: 'Aire acondicionado',
            category: 'HVAC',
            location: const Value('Living'),
          ),
        ],
        logs: [
          CachedMaintenanceLogsCompanion.insert(
            id: 'log-1',
            assetId: 'asset-1',
            householdId: 'hh-1',
            taskName: 'Revisión anual',
            nextServiceDate: const Value('2026-12-10'),
          ),
        ],
      );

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
      final maintenanceGateway = FakeMaintenanceGateway();
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_maintenance_button');

      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_offline_banner')),
          matching: find.text('Modo sin conexión · Mostrando datos guardados'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('maintenance_pending_sync_banner')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_total')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_overdue')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_asset-1')),
          matching: find.text('Atrasado'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_asset-2')),
          matching: find.text('Al día'),
        ),
        findsOneWidget,
      );

      // 1. Create local asset 'Lavarropas' offline
      await tester.tap(find.byKey(const Key('new_asset_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('asset_name_field')));
      await tester.enterText(
        find.byKey(const Key('asset_name_field')),
        'Lavarropas',
      );
      await tester.ensureVisible(find.byKey(const Key('asset_brand_field')));
      await tester.enterText(find.byKey(const Key('asset_brand_field')), 'LG');
      await tester.ensureVisible(find.byKey(const Key('asset_model_field')));
      await tester.enterText(
        find.byKey(const Key('asset_model_field')),
        'DirectDrive',
      );
      await tester.ensureVisible(find.byKey(const Key('asset_location_field')));
      await tester.enterText(
        find.byKey(const Key('asset_location_field')),
        'Lavadero',
      );
      await tester.ensureVisible(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.createAssetCalls, 0);
      expect(find.text('Lavarropas'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_total')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_pending_sync_banner')),
          matching: find.text('1 cambio pendiente de sincronizar'),
        ),
        findsOneWidget,
      );

      var cachedAssets = await db.getAssetsForHousehold('hh-1');
      final lavarropas = cachedAssets.firstWhere((a) => a.name == 'Lavarropas');
      expect(lavarropas.id, startsWith('local-asset-'));
      final localId = lavarropas.id;

      // 2. Create local asset 'Temporal' offline, then delete it offline
      await tester.tap(find.byKey(const Key('new_asset_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('asset_name_field')));
      await tester.enterText(
        find.byKey(const Key('asset_name_field')),
        'Temporal',
      );
      await tester.ensureVisible(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_pending_sync_banner')),
          matching: find.text('2 cambios pendientes de sincronizar'),
        ),
        findsOneWidget,
      );

      cachedAssets = await db.getAssetsForHousehold('hh-1');
      final tempLocalId =
          cachedAssets.firstWhere((a) => a.name == 'Temporal').id;

      await tester.scrollUntilVisible(
        find.byKey(Key('maintenance_delete_$tempLocalId')),
        200,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('maintenance_delete_$tempLocalId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_asset_button')));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('maintenance_asset_$tempLocalId')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_pending_sync_banner')),
          matching: find.text('1 cambio pendiente de sincronizar'),
        ),
        findsOneWidget,
      );
      final opsAfterLocalDelete = await db.getPendingSyncOperations(
        'hh-1',
        entityType: 'maintenance_asset',
      );
      expect(opsAfterLocalDelete.any((o) => o.entityId == tempLocalId), isFalse);

      // 3. Delete synced asset-1 offline
      await tester.ensureVisible(
        find.byKey(const Key('maintenance_delete_asset-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('maintenance_delete_asset-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_asset_button')));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(maintenanceGateway.deleteAssetCalls, 0);
      expect(find.byKey(const Key('maintenance_asset_asset-1')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_total')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_overdue')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_pending_sync_banner')),
          matching: find.text('2 cambios pendientes de sincronizar'),
        ),
        findsOneWidget,
      );

      cachedAssets = await db.getAssetsForHousehold('hh-1');
      expect(cachedAssets.map((a) => a.id), ['asset-2', localId]);
      expect(await db.getMaintenanceLogsForHousehold('hh-1'), isEmpty);

      final pendingOps = await db.getPendingSyncOperations(
        'hh-1',
        entityType: 'maintenance_asset',
      );
      expect(pendingOps, hasLength(2));
      expect(pendingOps[0].entityId, localId);
      expect(pendingOps[0].operation, 'CREATE');
      final createPayload =
          jsonDecode(pendingOps[0].payload) as Map<String, dynamic>;
      expect(createPayload['name'], 'Lavarropas');
      expect(createPayload['category'], 'APPLIANCE');
      expect(createPayload['model_number'], 'LG DirectDrive');
      expect(createPayload['location'], 'Lavadero');
      expect(createPayload['created_by'], 'user-1');

      expect(pendingOps[1].entityId, 'asset-1');
      expect(pendingOps[1].operation, 'DELETE');
    },
  );

  testWidgets(
    'syncs queued offline maintenance asset creations and deletions automatically on reconnect without duplicating or resurrecting records',
    (tester) async {
      final db = AppDatabase.inMemory();
      await db.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);
      await db.replaceMaintenanceDataForHousehold(
        householdId: 'hh-1',
        assets: [
          CachedAssetsCompanion.insert(
            id: 'asset-1',
            householdId: 'hh-1',
            name: 'Caldera',
            category: 'PLUMBING',
          ),
          CachedAssetsCompanion.insert(
            id: 'asset-2',
            householdId: 'hh-1',
            name: 'Aire acondicionado',
            category: 'HVAC',
            location: const Value('Living'),
          ),
        ],
        logs: [
          CachedMaintenanceLogsCompanion.insert(
            id: 'log-1',
            assetId: 'asset-1',
            householdId: 'hh-1',
            taskName: 'Revisión anual',
            nextServiceDate: const Value('2026-12-10'),
          ),
        ],
      );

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
      final maintenanceGateway = FakeMaintenanceGateway(
        assetsByHousehold: const {
          'hh-1': [
            AssetModel(
              id: 'asset-1',
              householdId: 'hh-1',
              name: 'Caldera',
              category: AssetCategory.plumbing,
            ),
            AssetModel(
              id: 'asset-2',
              householdId: 'hh-1',
              name: 'Aire acondicionado',
              category: AssetCategory.hvac,
              location: 'Living',
            ),
          ],
        },
        logsByHousehold: const {
          'hh-1': [
            MaintenanceLogModel(
              id: 'log-1',
              assetId: 'asset-1',
              householdId: 'hh-1',
              taskName: 'Revisión anual',
              nextServiceDate: '2026-12-10',
            ),
          ],
        },
      );
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_maintenance_button');

      // 1. Create 'Lavarropas' offline
      await tester.tap(find.byKey(const Key('new_asset_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('asset_name_field')));
      await tester.enterText(
        find.byKey(const Key('asset_name_field')),
        'Lavarropas',
      );
      await tester.ensureVisible(find.byKey(const Key('asset_brand_field')));
      await tester.enterText(find.byKey(const Key('asset_brand_field')), 'LG');
      await tester.ensureVisible(find.byKey(const Key('asset_model_field')));
      await tester.enterText(
        find.byKey(const Key('asset_model_field')),
        'DirectDrive',
      );
      await tester.ensureVisible(find.byKey(const Key('asset_location_field')));
      await tester.enterText(
        find.byKey(const Key('asset_location_field')),
        'Lavadero',
      );
      await tester.ensureVisible(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();

      // 2. Create 'Fantasma' offline, then delete it offline (cancels op)
      await tester.tap(find.byKey(const Key('new_asset_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('asset_name_field')));
      await tester.enterText(
        find.byKey(const Key('asset_name_field')),
        'Fantasma',
      );
      await tester.ensureVisible(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();

      final assetsBeforeReconnect = await db.getAssetsForHousehold('hh-1');
      final fantasmaId =
          assetsBeforeReconnect.firstWhere((a) => a.name == 'Fantasma').id;

      await tester.ensureVisible(
        find.byKey(Key('maintenance_delete_$fantasmaId')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('maintenance_delete_$fantasmaId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_asset_button')));
      await tester.pumpAndSettle();

      // 3. Delete synced asset-1 offline
      await tester.ensureVisible(
        find.byKey(const Key('maintenance_delete_asset-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('maintenance_delete_asset-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_asset_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.createAssetCalls, 0);
      expect(maintenanceGateway.deleteAssetCalls, 0);
      expect(
        await db.getPendingSyncOperations(
          'hh-1',
          entityType: 'maintenance_asset',
        ),
        hasLength(2),
      );

      // Reconnect triggers automatic FIFO sync
      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      expect(maintenanceGateway.createAssetCalls, 1);
      expect(maintenanceGateway.deleteAssetCalls, 1);

      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('maintenance_offline_banner')), findsNothing);
      expect(
        find.byKey(const Key('maintenance_pending_sync_banner')),
        findsNothing,
      );
      expect(find.byKey(const Key('maintenance_asset_asset-2')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_srv-asset-1')),
          matching: find.text('Lavarropas'),
        ),
        findsOneWidget,
      );
      expect(find.text('Caldera'), findsNothing);
      expect(find.text('Fantasma'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_total')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_upcoming')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_overdue')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
      expect(
        await db.getPendingSyncOperations(
          'hh-1',
          entityTypes: ['maintenance_asset', 'maintenance_log'],
        ),
        isEmpty,
      );

      final syncedAssets = await db.getAssetsForHousehold('hh-1');
      expect(syncedAssets.map((a) => a.id), ['asset-2', 'srv-asset-1']);
      expect(syncedAssets.any((a) => a.id.startsWith('local-asset-')), isFalse);
      final lavarropas = syncedAssets.firstWhere((a) => a.id == 'srv-asset-1');
      expect(lavarropas.name, 'Lavarropas');
      expect(lavarropas.modelNumber, 'LG DirectDrive');
      expect(lavarropas.location, 'Lavadero');
      expect(await db.getMaintenanceLogsForHousehold('hh-1'), isEmpty);

      // Idempotency check
      connectivity.setOnline(true);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('maintenance_refresh_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.createAssetCalls, 1);
      expect(maintenanceGateway.deleteAssetCalls, 1);
      expect(find.text('Caldera'), findsNothing);
      expect(find.text('Fantasma'), findsNothing);
      expect(await db.getAssetsForHousehold('hh-1'), hasLength(2));
    },
  );

  testWidgets(
    'registers a maintenance log online with quick date shortcuts, validates fields, and updates asset status and cache',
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
      final maintenanceGateway = FakeMaintenanceGateway(
        assetsByHousehold: const {
          'hh-1': [
            AssetModel(
              id: 'asset-1',
              householdId: 'hh-1',
              name: 'Caldera',
              category: AssetCategory.plumbing,
            ),
          ],
        },
        logsByHousehold: const {
          'hh-1': [
            MaintenanceLogModel(
              id: 'log-old',
              assetId: 'asset-1',
              householdId: 'hh-1',
              taskName: 'Revisión previa',
              serviceDate: '2026-01-15',
              nextServiceDate: '2026-12-10',
            ),
          ],
        },
      );
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_maintenance_button');

      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_asset-1')),
          matching: find.text('Atrasado'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_overdue')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('maintenance_add_log_asset-1')));
      await tester.pumpAndSettle();

      final performedByField = tester.widget<TextField>(
        find.byKey(const Key('log_performed_by_field')),
      );
      expect(performedByField.controller?.text, 'Ana Terán');
      expect(
        find.descendant(
          of: find.byKey(const Key('log_service_date_field')),
          matching: find.text('2026-12-20'),
        ),
        findsOneWidget,
      );

      // Validation 1: empty task
      await tester.ensureVisible(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('log_form_error'))).data,
        contains('La tarea realizada es obligatoria'),
      );
      expect(maintenanceGateway.createLogCalls, 0);

      // Validation 2: negative cost
      await tester.ensureVisible(find.byKey(const Key('log_task_field')));
      await tester.enterText(
        find.byKey(const Key('log_task_field')),
        'Limpieza de quemador',
      );
      await tester.ensureVisible(find.byKey(const Key('log_cost_field')));
      await tester.enterText(find.byKey(const Key('log_cost_field')), '-50');
      await tester.ensureVisible(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('log_form_error'))).data,
        contains('El costo debe ser mayor o igual a 0'),
      );
      expect(maintenanceGateway.createLogCalls, 0);

      // Validation 3: manual typing in next service date is blocked
      await tester.ensureVisible(find.byKey(const Key('log_cost_field')));
      await tester.enterText(find.byKey(const Key('log_cost_field')), '125.5');
      await tester.ensureVisible(
        find.byKey(const Key('log_next_service_date_field')),
      );
      await tester.enterText(
        find.byKey(const Key('log_next_service_date_field')),
        '2027-02-30',
      );
      await tester.pumpAndSettle();

      expect(find.text('2027-02-30'), findsNothing);
      expect(maintenanceGateway.createLogCalls, 0);

      // Quick date shortcut '+6 meses' + valid submit
      await tester.ensureVisible(find.byKey(const Key('log_suggest_6m')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('log_suggest_6m')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('log_next_service_date_field')),
          matching: find.text('2027-06-20'),
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(find.byKey(const Key('log_notes_field')));
      await tester.enterText(
        find.byKey(const Key('log_notes_field')),
        'Incluye garantía',
      );
      await tester.ensureVisible(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('save_log_button')), findsNothing);
      expect(maintenanceGateway.createLogCalls, 1);

      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_asset-1')),
          matching: find.text('Al día'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_asset-1')),
          matching: find.text('Último: 2026-12-20 · Próximo: 2027-06-20'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_overdue')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_upcoming')),
          matching: find.text('0'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_total')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      final cachedLogs = await db.getMaintenanceLogsForHousehold('hh-1');
      expect(cachedLogs, hasLength(2));
      final createdLog = cachedLogs.firstWhere((l) => l.id == 'srv-log-1');
      expect(createdLog.taskName, 'Limpieza de quemador');
      expect(createdLog.performedBy, 'Ana Terán');
      expect(createdLog.cost, 125.5);
      expect(createdLog.serviceDate, '2026-12-20');
      expect(createdLog.nextServiceDate, '2027-06-20');
      expect(createdLog.notes, 'Incluye garantía');
      expect(createdLog.createdBy, 'user-1');
    },
  );

  testWidgets(
    'views asset maintenance history, edits a log, and deletes a log online with confirmation updating asset status',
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
      final maintenanceGateway = FakeMaintenanceGateway(
        assetsByHousehold: const {
          'hh-1': [
            AssetModel(
              id: 'asset-1',
              householdId: 'hh-1',
              name: 'Caldera',
              category: AssetCategory.plumbing,
            ),
          ],
        },
        logsByHousehold: const {
          'hh-1': [
            MaintenanceLogModel(
              id: 'log-1',
              assetId: 'asset-1',
              householdId: 'hh-1',
              taskName: 'Revisión anual',
              performedBy: 'Técnico',
              serviceDate: '2026-01-15',
              nextServiceDate: '2026-12-10',
              cost: 80,
            ),
            MaintenanceLogModel(
              id: 'log-2',
              assetId: 'asset-1',
              householdId: 'hh-1',
              taskName: 'Limpieza de filtros',
              performedBy: 'Ana Terán',
              serviceDate: '2026-12-18',
              nextServiceDate: '2027-06-18',
              cost: 50,
              notes: 'Ok',
            ),
          ],
        },
      );
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_maintenance_button');

      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_asset-1')),
          matching: find.text('Al día'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('maintenance_history_asset-1')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('maintenance_history_sheet')), findsOneWidget);
      expect(find.byKey(const Key('maintenance_log_log-2')), findsOneWidget);
      expect(find.byKey(const Key('maintenance_log_log-1')), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const Key('maintenance_log_log-2'))).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const Key('maintenance_log_log-1'))).dy,
        ),
      );

      // Edit log-2
      await tester.tap(find.byKey(const Key('maintenance_log_edit_log-2')));
      await tester.pumpAndSettle();

      expect(find.text('Editar mantenimiento'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('log_task_field')))
            .controller
            ?.text,
        'Limpieza de filtros',
      );

      await tester.ensureVisible(find.byKey(const Key('log_task_field')));
      await tester.enterText(
        find.byKey(const Key('log_task_field')),
        'Limpieza profunda',
      );
      await tester.ensureVisible(find.byKey(const Key('log_cost_field')));
      await tester.enterText(find.byKey(const Key('log_cost_field')), '95');
      await _pickMaintenanceDate(
        tester,
        const Key('log_next_service_date_field'),
        '25',
      );
      await tester.ensureVisible(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.updateLogCalls, 1);
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_log_log-2')),
          matching: find.text('Limpieza profunda'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_log_log-2')),
          matching: find.textContaining('\$ 95'),
        ),
        findsOneWidget,
      );

      var cachedLogs = await db.getMaintenanceLogsForHousehold('hh-1');
      final editedLog = cachedLogs.firstWhere((l) => l.id == 'log-2');
      expect(editedLog.taskName, 'Limpieza profunda');
      expect(editedLog.cost, 95);
      expect(editedLog.nextServiceDate, '2027-06-25');

      // Delete log-2: cancel first, then confirm
      await tester.tap(find.byKey(const Key('maintenance_log_delete_log-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cancel_delete_log_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.deleteLogCalls, 0);
      expect(find.byKey(const Key('maintenance_log_log-2')), findsOneWidget);

      await tester.tap(find.byKey(const Key('maintenance_log_delete_log-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_log_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.deleteLogCalls, 1);
      expect(find.byKey(const Key('maintenance_log_log-2')), findsNothing);
      expect(find.byKey(const Key('maintenance_log_log-1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('close_history_sheet_button')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_asset-1')),
          matching: find.text('Atrasado'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_stat_overdue')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      cachedLogs = await db.getMaintenanceLogsForHousehold('hh-1');
      expect(cachedLogs.map((l) => l.id), ['log-1']);
    },
  );

  testWidgets(
    'registers, edits, and deletes maintenance logs offline including on local assets and cancels queued ops for unsynced local logs',
    (tester) async {
      final db = AppDatabase.inMemory();
      await db.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);
      await db.replaceMaintenanceDataForHousehold(
        householdId: 'hh-1',
        assets: [
          CachedAssetsCompanion.insert(
            id: 'asset-1',
            householdId: 'hh-1',
            name: 'Caldera',
            category: 'PLUMBING',
          ),
        ],
        logs: [
          CachedMaintenanceLogsCompanion.insert(
            id: 'log-1',
            assetId: 'asset-1',
            householdId: 'hh-1',
            taskName: 'Revisión vieja',
            serviceDate: const Value('2026-01-15'),
            nextServiceDate: const Value('2026-12-10'),
          ),
          CachedMaintenanceLogsCompanion.insert(
            id: 'log-2',
            assetId: 'asset-1',
            householdId: 'hh-1',
            taskName: 'Limpieza reciente',
            serviceDate: const Value('2026-12-18'),
            nextServiceDate: const Value('2027-06-18'),
            cost: const Value(50),
          ),
        ],
      );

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
      final maintenanceGateway = FakeMaintenanceGateway();
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_maintenance_button');

      // 1. Create local asset 'Lavarropas' offline, then register a local log on it
      await tester.tap(find.byKey(const Key('new_asset_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('asset_name_field')));
      await tester.enterText(
        find.byKey(const Key('asset_name_field')),
        'Lavarropas',
      );
      await tester.ensureVisible(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();

      final cachedAssets = await db.getAssetsForHousehold('hh-1');
      final localAssetId =
          cachedAssets.firstWhere((a) => a.name == 'Lavarropas').id;
      expect(localAssetId, startsWith('local-asset-'));

      await tester.ensureVisible(
        find.byKey(Key('maintenance_add_log_$localAssetId')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('maintenance_add_log_$localAssetId')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('log_task_field')));
      await tester.enterText(
        find.byKey(const Key('log_task_field')),
        'Instalación',
      );
      await tester.ensureVisible(find.byKey(const Key('log_cost_field')));
      await tester.enterText(find.byKey(const Key('log_cost_field')), '100');
      await tester.ensureVisible(find.byKey(const Key('log_suggest_3m')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('log_suggest_3m')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.createLogCalls, 0);
      expect(
        find.descendant(
          of: find.byKey(Key('maintenance_asset_$localAssetId')),
          matching: find.text('Último: 2026-12-20 · Próximo: 2027-03-20'),
        ),
        findsOneWidget,
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_pending_sync_banner')),
          matching: find.text('2 cambios pendientes de sincronizar'),
        ),
        findsOneWidget,
      );

      // 2. Open history on asset-1: edit synced log-2, delete synced log-1,
      // and create+edit+delete local log 'Temporal' (cancels queued ops)
      await tester.ensureVisible(
        find.byKey(const Key('maintenance_history_asset-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('maintenance_history_asset-1')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('maintenance_log_edit_log-2')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('log_task_field')));
      await tester.enterText(
        find.byKey(const Key('log_task_field')),
        'Limpieza ajustada',
      );
      await tester.ensureVisible(find.byKey(const Key('log_cost_field')));
      await tester.enterText(find.byKey(const Key('log_cost_field')), '75');
      await tester.ensureVisible(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.updateLogCalls, 0);
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_log_log-2')),
          matching: find.text('Limpieza ajustada'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('maintenance_log_delete_log-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_log_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.deleteLogCalls, 0);
      expect(find.byKey(const Key('maintenance_log_log-1')), findsNothing);

      await tester.tap(find.byKey(const Key('history_add_log_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('log_task_field')));
      await tester.enterText(
        find.byKey(const Key('log_task_field')),
        'Temporal',
      );
      await tester.ensureVisible(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();

      var cachedLogs = await db.getMaintenanceLogsForHousehold('hh-1');
      final tempLogId =
          cachedLogs.firstWhere((l) => l.taskName == 'Temporal').id;
      expect(tempLogId, startsWith('local-log-'));

      await tester.ensureVisible(
        find.byKey(Key('maintenance_log_edit_$tempLogId')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('maintenance_log_edit_$tempLogId')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('log_cost_field')));
      await tester.enterText(find.byKey(const Key('log_cost_field')), '30');
      await tester.ensureVisible(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(Key('maintenance_log_delete_$tempLogId')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('maintenance_log_delete_$tempLogId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_log_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(Key('maintenance_log_$tempLogId')), findsNothing);

      await tester.tap(find.byKey(const Key('close_history_sheet_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.createAssetCalls, 0);
      expect(maintenanceGateway.createLogCalls, 0);
      expect(maintenanceGateway.updateLogCalls, 0);
      expect(maintenanceGateway.deleteLogCalls, 0);

      await tester.drag(find.byType(ListView).first, const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_pending_sync_banner')),
          matching: find.text('4 cambios pendientes de sincronizar'),
        ),
        findsOneWidget,
      );

      cachedLogs = await db.getMaintenanceLogsForHousehold('hh-1');
      expect(cachedLogs, hasLength(2));
      final log2 = cachedLogs.firstWhere((l) => l.id == 'log-2');
      expect(log2.taskName, 'Limpieza ajustada');
      expect(log2.cost, 75);
      final installLog =
          cachedLogs.firstWhere((l) => l.taskName == 'Instalación');
      expect(installLog.assetId, localAssetId);
      expect(installLog.cost, 100);
      expect(installLog.nextServiceDate, '2027-03-20');

      final pendingOps = await db.getPendingSyncOperations(
        'hh-1',
        entityTypes: ['maintenance_asset', 'maintenance_log'],
      );
      expect(pendingOps, hasLength(4));
      expect(pendingOps.any((o) => o.entityId == tempLogId), isFalse);
      expect(pendingOps[0].entityType, 'maintenance_asset');
      expect(pendingOps[0].operation, 'CREATE');
      expect(pendingOps[0].entityId, localAssetId);

      expect(pendingOps[1].entityType, 'maintenance_log');
      expect(pendingOps[1].operation, 'CREATE');
      expect(pendingOps[1].entityId, installLog.id);
      final createLogPayload =
          jsonDecode(pendingOps[1].payload) as Map<String, dynamic>;
      expect(createLogPayload['asset_id'], localAssetId);

      expect(pendingOps[2].entityType, 'maintenance_log');
      expect(pendingOps[2].operation, 'UPDATE');
      expect(pendingOps[2].entityId, 'log-2');
      final updateLogPayload =
          jsonDecode(pendingOps[2].payload) as Map<String, dynamic>;
      expect(updateLogPayload['task_name'], 'Limpieza ajustada');
      expect(updateLogPayload['cost'], 75);

      expect(pendingOps[3].entityType, 'maintenance_log');
      expect(pendingOps[3].operation, 'DELETE');
      expect(pendingOps[3].entityId, 'log-1');
    },
  );

  testWidgets(
    'syncs queued offline parent assets and maintenance log creations, edits, and deletions in order on reconnect without duplicates',
    (tester) async {
      final db = AppDatabase.inMemory();
      await db.replaceHouseholds('user-1', [
        CachedHouseholdsCompanion.insert(
          userId: 'user-1',
          householdId: 'hh-1',
          name: 'Casa Norte',
          inviteCode: 'NORTE123',
          ownerId: 'user-1',
          role: 'OWNER',
        ),
      ]);
      await db.replaceMaintenanceDataForHousehold(
        householdId: 'hh-1',
        assets: [
          CachedAssetsCompanion.insert(
            id: 'asset-1',
            householdId: 'hh-1',
            name: 'Caldera',
            category: 'PLUMBING',
          ),
        ],
        logs: [
          CachedMaintenanceLogsCompanion.insert(
            id: 'log-1',
            assetId: 'asset-1',
            householdId: 'hh-1',
            taskName: 'Revisión vieja',
            serviceDate: const Value('2026-01-15'),
            nextServiceDate: const Value('2026-12-10'),
          ),
          CachedMaintenanceLogsCompanion.insert(
            id: 'log-2',
            assetId: 'asset-1',
            householdId: 'hh-1',
            taskName: 'Limpieza reciente',
            serviceDate: const Value('2026-12-18'),
            nextServiceDate: const Value('2027-06-18'),
            cost: const Value(50),
          ),
        ],
      );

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
      final maintenanceGateway = FakeMaintenanceGateway(
        assetsByHousehold: const {
          'hh-1': [
            AssetModel(
              id: 'asset-1',
              householdId: 'hh-1',
              name: 'Caldera',
              category: AssetCategory.plumbing,
            ),
          ],
        },
        logsByHousehold: const {
          'hh-1': [
            MaintenanceLogModel(
              id: 'log-1',
              assetId: 'asset-1',
              householdId: 'hh-1',
              taskName: 'Revisión vieja',
              serviceDate: '2026-01-15',
              nextServiceDate: '2026-12-10',
            ),
            MaintenanceLogModel(
              id: 'log-2',
              assetId: 'asset-1',
              householdId: 'hh-1',
              taskName: 'Limpieza reciente',
              serviceDate: '2026-12-18',
              nextServiceDate: '2027-06-18',
              cost: 50,
            ),
          ],
        },
      );
      final connectivity = FakeConnectivityMonitor(online: false);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_maintenance_button');

      // 1. Create local asset 'Lavarropas'
      await tester.tap(find.byKey(const Key('new_asset_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('asset_name_field')));
      await tester.enterText(
        find.byKey(const Key('asset_name_field')),
        'Lavarropas',
      );
      await tester.ensureVisible(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();

      final localAssets = await db.getAssetsForHousehold('hh-1');
      final localAssetId =
          localAssets.firstWhere((a) => a.name == 'Lavarropas').id;

      // 2. Register local log 'Instalación' on localAssetId
      await tester.ensureVisible(
        find.byKey(Key('maintenance_add_log_$localAssetId')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('maintenance_add_log_$localAssetId')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('log_task_field')));
      await tester.enterText(
        find.byKey(const Key('log_task_field')),
        'Instalación',
      );
      await tester.ensureVisible(find.byKey(const Key('log_cost_field')));
      await tester.enterText(find.byKey(const Key('log_cost_field')), '100');
      await tester.ensureVisible(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();

      var localLogs = await db.getMaintenanceLogsForHousehold('hh-1');
      final localInstallLogId =
          localLogs.firstWhere((l) => l.taskName == 'Instalación').id;

      // 3. Edit local log 'Instalación' on localAssetId (cost 150, +6 meses)
      await tester.ensureVisible(
        find.byKey(Key('maintenance_history_$localAssetId')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('maintenance_history_$localAssetId')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(Key('maintenance_log_edit_$localInstallLogId')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('log_cost_field')));
      await tester.enterText(find.byKey(const Key('log_cost_field')), '150');
      await tester.ensureVisible(find.byKey(const Key('log_suggest_6m')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('log_suggest_6m')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('close_history_sheet_button')));
      await tester.pumpAndSettle();

      // 4. Open history of asset-1: edit log-2, delete log-1, create+delete 'Fantasma'
      await tester.ensureVisible(
        find.byKey(const Key('maintenance_history_asset-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('maintenance_history_asset-1')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('maintenance_log_edit_log-2')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('log_task_field')));
      await tester.enterText(
        find.byKey(const Key('log_task_field')),
        'Limpieza final',
      );
      await tester.ensureVisible(find.byKey(const Key('log_cost_field')));
      await tester.enterText(find.byKey(const Key('log_cost_field')), '90');
      await tester.ensureVisible(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('maintenance_log_delete_log-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_log_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('history_add_log_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('log_task_field')));
      await tester.enterText(
        find.byKey(const Key('log_task_field')),
        'Fantasma',
      );
      await tester.ensureVisible(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();

      localLogs = await db.getMaintenanceLogsForHousehold('hh-1');
      final fantasmaId =
          localLogs.firstWhere((l) => l.taskName == 'Fantasma').id;
      await tester.ensureVisible(
        find.byKey(Key('maintenance_log_delete_$fantasmaId')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('maintenance_log_delete_$fantasmaId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_delete_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('close_history_sheet_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.createAssetCalls, 0);
      expect(maintenanceGateway.createLogCalls, 0);
      expect(maintenanceGateway.updateLogCalls, 0);
      expect(maintenanceGateway.deleteLogCalls, 0);
      expect(
        await db.getPendingSyncOperations(
          'hh-1',
          entityTypes: ['maintenance_asset', 'maintenance_log'],
        ),
        hasLength(5),
      );

      // Reconnect triggers automatic parent-child FIFO sync
      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      expect(maintenanceGateway.createAssetCalls, 1);
      expect(maintenanceGateway.createLogCalls, 1);
      expect(maintenanceGateway.updateLogCalls, 2);
      expect(maintenanceGateway.deleteLogCalls, 1);

      await tester.drag(find.byType(ListView).first, const Offset(0, 600));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('maintenance_offline_banner')), findsNothing);
      expect(
        find.byKey(const Key('maintenance_pending_sync_banner')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_srv-asset-1')),
          matching: find.text('Lavarropas'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('maintenance_asset_srv-asset-1')),
          matching: find.text('Último: 2026-12-20 · Próximo: 2027-06-20'),
        ),
        findsOneWidget,
      );
      expect(
        await db.getPendingSyncOperations(
          'hh-1',
          entityTypes: ['maintenance_asset', 'maintenance_log'],
        ),
        isEmpty,
      );

      final syncedAssets = await db.getAssetsForHousehold('hh-1');
      expect(syncedAssets.map((a) => a.id), ['asset-1', 'srv-asset-1']);
      expect(syncedAssets.any((a) => a.id.startsWith('local-asset-')), isFalse);

      final syncedLogs = await db.getMaintenanceLogsForHousehold('hh-1');
      expect(syncedLogs, hasLength(2));
      expect(syncedLogs.any((l) => l.id.startsWith('local-log-')), isFalse);
      final syncedInstall =
          syncedLogs.firstWhere((l) => l.id == 'srv-log-1');
      expect(syncedInstall.assetId, 'srv-asset-1');
      expect(syncedInstall.taskName, 'Instalación');
      expect(syncedInstall.cost, 150);
      expect(syncedInstall.nextServiceDate, '2027-06-20');

      final syncedLog2 = syncedLogs.firstWhere((l) => l.id == 'log-2');
      expect(syncedLog2.assetId, 'asset-1');
      expect(syncedLog2.taskName, 'Limpieza final');
      expect(syncedLog2.cost, 90);

      // Idempotency check
      connectivity.setOnline(true);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('maintenance_refresh_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.createAssetCalls, 1);
      expect(maintenanceGateway.createLogCalls, 1);
      expect(maintenanceGateway.updateLogCalls, 2);
      expect(maintenanceGateway.deleteLogCalls, 1);
      expect(await db.getAssetsForHousehold('hh-1'), hasLength(2));
      expect(await db.getMaintenanceLogsForHousehold('hh-1'), hasLength(2));
    },
  );

  testWidgets(
    'creates maintenance asset with purchase and warranty dates chosen from Spanish calendar online and offline, blocking manual typing and allowing clear',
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
      final maintenanceGateway = FakeMaintenanceGateway();
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_maintenance_button');

      // Online asset creation
      await tester.tap(find.byKey(const Key('new_asset_button')));
      await tester.pumpAndSettle();

      final purchaseField = find.byKey(const Key('asset_purchase_date_field'));
      final warrantyField = find.byKey(const Key('asset_warranty_date_field'));

      await tester.ensureVisible(purchaseField);
      await tester.pumpAndSettle();
      await tester.enterText(purchaseField, '2026-02-30');
      await tester.pumpAndSettle();
      expect(find.text('2026-02-30'), findsNothing);

      await tester.ensureVisible(warrantyField);
      await tester.pumpAndSettle();
      await tester.enterText(warrantyField, '2028-13-01');
      await tester.pumpAndSettle();
      expect(find.text('2028-13-01'), findsNothing);

      await tester.ensureVisible(purchaseField);
      await tester.pumpAndSettle();
      await tester.tap(purchaseField);
      await tester.pumpAndSettle();

      final calendarDialog = find.byType(DatePickerDialog);
      expect(calendarDialog, findsOneWidget);
      expect(
        find.descendant(
          of: calendarDialog,
          matching: find.textContaining(
            RegExp('diciembre', caseSensitive: false),
          ),
        ),
        findsWidgets,
      );
      expect(
        find.descendant(of: calendarDialog, matching: find.text('ACEPTAR')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: calendarDialog, matching: find.text('Cancelar')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: calendarDialog, matching: find.byIcon(Icons.edit)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: calendarDialog,
          matching: find.byIcon(Icons.edit_outlined),
        ),
        findsNothing,
      );

      await tester.tap(
        find.descendant(of: calendarDialog, matching: find.text('10')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: calendarDialog, matching: find.text('ACEPTAR')),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: purchaseField, matching: find.text('2026-12-10')),
        findsOneWidget,
      );

      await _pickMaintenanceDate(
        tester,
        const Key('asset_warranty_date_field'),
        '28',
      );
      expect(
        find.descendant(of: warrantyField, matching: find.text('2026-12-28')),
        findsOneWidget,
      );

      final warrantyClear = find.byKey(
        const Key('asset_warranty_date_clear_button'),
      );
      await tester.ensureVisible(warrantyClear);
      await tester.pumpAndSettle();
      await tester.tap(warrantyClear);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: warrantyField, matching: find.text('2026-12-28')),
        findsNothing,
      );

      await _pickMaintenanceDate(
        tester,
        const Key('asset_warranty_date_field'),
        '29',
      );
      expect(
        find.descendant(of: warrantyField, matching: find.text('2026-12-29')),
        findsOneWidget,
      );

      await tester.ensureVisible(find.byKey(const Key('asset_name_field')));
      await tester.enterText(
        find.byKey(const Key('asset_name_field')),
        'Lavarropas',
      );
      await tester.ensureVisible(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.createAssetCalls, 1);
      final remoteOnline = (await maintenanceGateway.getMaintenanceData('hh-1'))
          .assets
          .firstWhere((a) => a.name == 'Lavarropas');
      expect(remoteOnline.purchaseDate, '2026-12-10');
      expect(remoteOnline.warrantyExpiry, '2026-12-29');
      final cachedOnline = (await db.getAssetsForHousehold('hh-1')).firstWhere(
        (a) => a.name == 'Lavarropas',
      );
      expect(cachedOnline.purchaseDate, '2026-12-10');
      expect(cachedOnline.warrantyExpiry, '2026-12-29');

      // Offline asset creation with cleared optional warranty
      connectivity.setOnline(false);
      await tester.tap(find.byKey(const Key('new_asset_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('asset_name_field')),
        'Microondas',
      );
      await _pickMaintenanceDate(
        tester,
        const Key('asset_purchase_date_field'),
        '12',
      );
      await _pickMaintenanceDate(
        tester,
        const Key('asset_warranty_date_field'),
        '15',
      );
      await tester.ensureVisible(
        find.byKey(const Key('asset_warranty_date_clear_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('asset_warranty_date_clear_button')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.createAssetCalls, 1);
      final cachedOffline = (await db.getAssetsForHousehold('hh-1')).firstWhere(
        (a) => a.name == 'Microondas',
      );
      expect(cachedOffline.purchaseDate, '2026-12-12');
      expect(cachedOffline.warrantyExpiry, isNull);

      connectivity.setOnline(true);
      await tester.pumpAndSettle();

      final remoteOffline =
          (await maintenanceGateway.getMaintenanceData('hh-1')).assets
              .firstWhere((a) => a.name == 'Microondas');
      expect(remoteOffline.purchaseDate, '2026-12-12');
      expect(remoteOffline.warrantyExpiry, isNull);
    },
  );

  testWidgets(
    'creates and edits maintenance log dates from Spanish calendar with quick shortcuts and optional next service clear',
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
      final maintenanceGateway = FakeMaintenanceGateway(
        assetsByHousehold: const {
          'hh-1': [
            AssetModel(
              id: 'asset-1',
              householdId: 'hh-1',
              name: 'Caldera',
              category: AssetCategory.plumbing,
            ),
          ],
        },
      );
      final connectivity = FakeConnectivityMonitor(online: true);

      addTearDown(db.close);
      addTearDown(authGateway.dispose);
      addTearDown(connectivity.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
            appDatabaseProvider.overrideWithValue(db),
            dashboardGatewayProvider.overrideWithValue(
              const FakeDashboardGateway(),
            ),
            maintenanceGatewayProvider.overrideWithValue(maintenanceGateway),
            connectivityMonitorProvider.overrideWithValue(connectivity),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 20)),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await openSecondaryModule(tester, 'open_maintenance_button');

      await tester.tap(find.byKey(const Key('maintenance_add_log_asset-1')));
      await tester.pumpAndSettle();

      final serviceField = find.byKey(const Key('log_service_date_field'));
      final nextField = find.byKey(const Key('log_next_service_date_field'));

      expect(
        find.descendant(of: serviceField, matching: find.text('2026-12-20')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: serviceField, matching: find.byIcon(Icons.clear)),
        findsNothing,
      );

      await tester.ensureVisible(serviceField);
      await tester.pumpAndSettle();
      await tester.enterText(serviceField, 'bad-date');
      await tester.pumpAndSettle();
      expect(find.text('bad-date'), findsNothing);

      await tester.ensureVisible(nextField);
      await tester.pumpAndSettle();
      await tester.enterText(nextField, '2027-02-30');
      await tester.pumpAndSettle();
      expect(find.text('2027-02-30'), findsNothing);

      await _pickMaintenanceDate(
        tester,
        const Key('log_service_date_field'),
        '15',
      );
      expect(
        find.descendant(of: serviceField, matching: find.text('2026-12-15')),
        findsOneWidget,
      );

      final suggest3m = find.byKey(const Key('log_suggest_3m'));
      await tester.ensureVisible(suggest3m);
      await tester.pumpAndSettle();
      await tester.tap(suggest3m);
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: nextField, matching: find.text('2027-03-15')),
        findsOneWidget,
      );

      await tester.ensureVisible(nextField);
      await tester.pumpAndSettle();
      await tester.tap(nextField);
      await tester.pumpAndSettle();

      final calendarDialog = find.byType(DatePickerDialog);
      expect(calendarDialog, findsOneWidget);
      expect(
        find.descendant(
          of: calendarDialog,
          matching: find.textContaining(RegExp('marzo', caseSensitive: false)),
        ),
        findsWidgets,
      );
      await tester.tap(
        find.descendant(of: calendarDialog, matching: find.text('22')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: calendarDialog, matching: find.text('ACEPTAR')),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: nextField, matching: find.text('2027-03-22')),
        findsOneWidget,
      );

      await tester.ensureVisible(find.byKey(const Key('log_task_field')));
      await tester.enterText(
        find.byKey(const Key('log_task_field')),
        'Purgar radiadores',
      );
      await tester.ensureVisible(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.createLogCalls, 1);
      final remoteCreated =
          (await maintenanceGateway.getMaintenanceData('hh-1')).logs.firstWhere(
            (l) => l.id == 'srv-log-1',
          );
      expect(remoteCreated.serviceDate, '2026-12-15');
      expect(remoteCreated.nextServiceDate, '2027-03-22');
      final cachedCreated = (await db.getMaintenanceLogsForHousehold('hh-1'))
          .firstWhere((l) => l.id == 'srv-log-1');
      expect(cachedCreated.serviceDate, '2026-12-15');
      expect(cachedCreated.nextServiceDate, '2027-03-22');

      // Edit log from history and clear optional next service date
      await tester.tap(find.byKey(const Key('maintenance_history_asset-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('maintenance_log_edit_srv-log-1')));
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: serviceField, matching: find.text('2026-12-15')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: nextField, matching: find.text('2027-03-22')),
        findsOneWidget,
      );

      final clearNext = find.byKey(
        const Key('log_next_service_date_clear_button'),
      );
      await tester.ensureVisible(clearNext);
      await tester.pumpAndSettle();
      await tester.tap(clearNext);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_log_button')));
      await tester.pumpAndSettle();

      expect(maintenanceGateway.updateLogCalls, 1);
      final remoteCleared =
          (await maintenanceGateway.getMaintenanceData('hh-1')).logs.firstWhere(
            (l) => l.id == 'srv-log-1',
          );
      expect(remoteCleared.serviceDate, '2026-12-15');
      expect(remoteCleared.nextServiceDate, isNull);
      final cachedCleared = (await db.getMaintenanceLogsForHousehold('hh-1'))
          .firstWhere((l) => l.id == 'srv-log-1');
      expect(cachedCleared.serviceDate, '2026-12-15');
      expect(cachedCleared.nextServiceDate, isNull);
    },
  );
}

Future<void> _pickMaintenanceDate(
  WidgetTester tester,
  Key fieldKey,
  String day,
) async {
  final field = find.byKey(fieldKey);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
  final calendarDialog = find.byType(DatePickerDialog);
  await tester.tap(
    find.descendant(of: calendarDialog, matching: find.text(day)),
  );
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(of: calendarDialog, matching: find.text('ACEPTAR')),
  );
  await tester.pumpAndSettle();
}
