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

class FakeAuthGateway implements AuthGateway {
  FakeAuthGateway({AuthUser? initialUser}) : _currentUser = initialUser;

  AuthUser? _currentUser;
  final _controller = StreamController<AuthUser?>.broadcast();

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Stream<AuthUser?> get onAuthStateChange => _controller.stream;

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<void> signOut() async {
    _currentUser = null;
    _controller.add(null);
  }

  void dispose() {
    _controller.close();
  }
}

class FakeHouseholdGateway implements HouseholdGateway {
  FakeHouseholdGateway({List<UserHousehold> households = const []})
    : _households = List.of(households);

  final List<UserHousehold> _households;

  @override
  Future<List<UserHousehold>> getUserHouseholds(String userId) async {
    return List.of(_households);
  }

  @override
  Future<UserHousehold> createHousehold({
    required String name,
    required String userId,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<List<HouseholdMemberDetails>> getHouseholdMembers(
    String householdId,
  ) async {
    return const [];
  }

  @override
  Future<void> updateMemberRole({
    required String householdId,
    required String userId,
    required HouseholdRole newRole,
  }) async {}

  @override
  Future<void> removeMember({
    required String householdId,
    required String userId,
  }) async {}
}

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

      await tester.tap(find.byKey(const Key('open_maintenance_button')));
      await tester.pumpAndSettle();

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

      await tester.tap(find.byKey(const Key('open_maintenance_button')));
      await tester.pumpAndSettle();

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

      await tester.tap(find.byKey(const Key('open_maintenance_button')));
      await tester.pumpAndSettle();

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

      // Validation 2: invalid purchase date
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
      await tester.ensureVisible(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('asset_form_error'))).data,
        contains('La fecha de compra'),
      );
      expect(maintenanceGateway.createAssetCalls, 0);

      // Validation 3: invalid warranty date
      await tester.ensureVisible(
        find.byKey(const Key('asset_purchase_date_field')),
      );
      await tester.enterText(
        find.byKey(const Key('asset_purchase_date_field')),
        '2025-05-10',
      );
      await tester.ensureVisible(
        find.byKey(const Key('asset_warranty_date_field')),
      );
      await tester.enterText(
        find.byKey(const Key('asset_warranty_date_field')),
        '2028-13-01',
      );
      await tester.ensureVisible(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_asset_button')));
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('asset_form_error'))).data,
        contains('La fecha de garantía'),
      );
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
      await tester.ensureVisible(
        find.byKey(const Key('asset_purchase_date_field')),
      );
      await tester.enterText(
        find.byKey(const Key('asset_purchase_date_field')),
        '2025-05-10',
      );
      await tester.ensureVisible(
        find.byKey(const Key('asset_warranty_date_field')),
      );
      await tester.enterText(
        find.byKey(const Key('asset_warranty_date_field')),
        '2028-05-10',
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
      expect(created.purchaseDate, '2025-05-10');
      expect(created.warrantyExpiry, '2028-05-10');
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

      await tester.tap(find.byKey(const Key('open_maintenance_button')));
      await tester.pumpAndSettle();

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

      await tester.ensureVisible(
        find.byKey(Key('maintenance_delete_$tempLocalId')),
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

      await tester.tap(find.byKey(const Key('open_maintenance_button')));
      await tester.pumpAndSettle();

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
}
