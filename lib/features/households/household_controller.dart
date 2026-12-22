import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_os_mobile/core/database/app_database.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/dashboard/dashboard_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';

/// Reactive current authenticated user backed by [AuthGateway].
class CurrentAuthUserNotifier extends Notifier<AuthUser?> {
  @override
  AuthUser? build() {
    final gateway = ref.watch(authGatewayProvider);
    final subscription = gateway.onAuthStateChange.listen((user) {
      state = user;
    });
    ref.onDispose(subscription.cancel);
    return gateway.currentUser;
  }
}

final currentAuthUserProvider =
    NotifierProvider<CurrentAuthUserNotifier, AuthUser?>(
  CurrentAuthUserNotifier.new,
);

/// State of the user's households.
class HouseholdState {
  const HouseholdState({
    this.households = const [],
    this.activeHouseholdId,
    this.isLoading = false,
  });

  final List<UserHousehold> households;
  final String? activeHouseholdId;
  final bool isLoading;

  /// Currently selected household, falling back to the first membership.
  UserHousehold? get activeHousehold {
    if (households.isEmpty) return null;
    for (final item in households) {
      if (item.household.id == activeHouseholdId) {
        return item;
      }
    }
    return households.first;
  }
}

/// Loads and manages the authenticated user's households.
class HouseholdController extends Notifier<HouseholdState> {
  @override
  HouseholdState build() {
    final user = ref.watch(currentAuthUserProvider);
    if (user == null) {
      return const HouseholdState();
    }

    var disposed = false;
    ref.onDispose(() => disposed = true);

    Future.microtask(() async {
      try {
        final db = ref.read(appDatabaseProvider);
        final online = await ref.read(connectivityMonitorProvider).isOnline();
        List<UserHousehold> list;

        if (online) {
          try {
            list = await ref
                .read(householdGatewayProvider)
                .getUserHouseholds(user.id);
            if (db != null) {
              await _cacheHouseholds(db, user.id, list);
            }
          } catch (_) {
            list = db != null
                ? await _readCachedHouseholds(db, user.id)
                : const [];
          }
        } else {
          list =
              db != null ? await _readCachedHouseholds(db, user.id) : const [];
        }

        final store = ref.read(activeHouseholdStoreProvider);
        final storedId = await store.readActiveHouseholdId();
        final selectedId = list.any((item) => item.household.id == storedId)
            ? storedId
            : (list.isNotEmpty ? list.first.household.id : null);

        if (selectedId != storedId) {
          await store.saveActiveHouseholdId(selectedId);
        }

        if (!disposed) {
          state = HouseholdState(
            households: list,
            activeHouseholdId: selectedId,
            isLoading: false,
          );
        }
      } catch (_) {
        if (!disposed) {
          state = const HouseholdState(isLoading: false);
        }
      }
    });

    return const HouseholdState(isLoading: true);
  }

  /// Creates a new household, marks it active, and persists the selection.
  Future<void> createHousehold(String name) async {
    final user = ref.read(currentAuthUserProvider);
    if (user == null) {
      throw const HouseholdFailure('Debés iniciar sesión para crear un hogar.');
    }

    final created = await ref.read(householdGatewayProvider).createHousehold(
          name: name.trim(),
          userId: user.id,
        );
    final updatedList = [...state.households, created];
    await ref
        .read(activeHouseholdStoreProvider)
        .saveActiveHouseholdId(created.household.id);

    final db = ref.read(appDatabaseProvider);
    if (db != null) {
      await _cacheHouseholds(db, user.id, updatedList);
    }

    state = HouseholdState(
      households: updatedList,
      activeHouseholdId: created.household.id,
      isLoading: false,
    );
  }

  /// Joins an existing household by invite code, marks it active, and caches it.
  Future<void> joinHouseholdByInviteCode(String rawCode) async {
    final user = ref.read(currentAuthUserProvider);
    if (user == null) {
      throw const HouseholdFailure(
        'Debes iniciar sesión para unirte a un hogar.',
      );
    }

    final code = extractInviteCode(rawCode);
    if (code == null) {
      throw const HouseholdFailure('Ingresa un código de invitación válido.');
    }

    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      throw const HouseholdFailure(
        'Se requiere conexión a internet para unirte a un hogar.',
      );
    }

    final joined = await ref
        .read(householdGatewayProvider)
        .joinHouseholdByInviteCode(code);
    final updatedList = [
      ...state.households.where((h) => h.household.id != joined.household.id),
      joined,
    ];
    await ref
        .read(activeHouseholdStoreProvider)
        .saveActiveHouseholdId(joined.household.id);

    final db = ref.read(appDatabaseProvider);
    if (db != null) {
      await _cacheHouseholds(db, user.id, updatedList);
    }

    state = HouseholdState(
      households: updatedList,
      activeHouseholdId: joined.household.id,
      isLoading: false,
    );
  }

  /// Renames the active household when the current user is owner or admin.
  Future<void> renameActiveHousehold(String rawName) async {
    final user = ref.read(currentAuthUserProvider);
    final active = state.activeHousehold;
    if (user == null || active == null) {
      throw const HouseholdFailure('No hay un hogar activo seleccionado.');
    }
    if (active.role != HouseholdRole.owner &&
        active.role != HouseholdRole.admin) {
      throw const HouseholdFailure(
        'No tienes permiso para renombrar este hogar.',
      );
    }

    final trimmed = rawName.trim();
    if (trimmed.isEmpty) {
      throw const HouseholdFailure('El nombre es requerido');
    }
    if (trimmed.length < 2) {
      throw const HouseholdFailure('El nombre debe tener al menos 2 caracteres');
    }
    if (trimmed.length > 100) {
      throw const HouseholdFailure(
        'El nombre no puede exceder 100 caracteres',
      );
    }

    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      throw const HouseholdFailure(
        'Se requiere conexión a internet para renombrar el hogar.',
      );
    }

    final updated = await ref
        .read(householdGatewayProvider)
        .renameHousehold(householdId: active.household.id, name: trimmed);
    final updatedList = [
      for (final item in state.households)
        if (item.household.id == updated.id)
          UserHousehold(household: updated, role: item.role)
        else
          item,
    ];

    final db = ref.read(appDatabaseProvider);
    if (db != null) {
      await _cacheHouseholds(db, user.id, updatedList);
    }

    state = HouseholdState(
      households: updatedList,
      activeHouseholdId: state.activeHouseholdId,
      isLoading: false,
    );
  }

  /// Regenerates the invite code for the active household (owner/admin only).
  Future<String> regenerateActiveInviteCode() async {
    final user = ref.read(currentAuthUserProvider);
    final active = state.activeHousehold;
    if (user == null || active == null) {
      throw const HouseholdFailure('No hay un hogar activo seleccionado.');
    }
    if (active.role != HouseholdRole.owner &&
        active.role != HouseholdRole.admin) {
      throw const HouseholdFailure(
        'No tienes permiso para regenerar el código.',
      );
    }

    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      throw const HouseholdFailure(
        'Se requiere conexión a internet para regenerar el código de invitación.',
      );
    }

    final newCode = await ref
        .read(householdGatewayProvider)
        .regenerateInviteCode(active.household.id);
    final updatedList = [
      for (final item in state.households)
        if (item.household.id == active.household.id)
          UserHousehold(
            household: Household(
              id: item.household.id,
              name: item.household.name,
              inviteCode: newCode,
              ownerId: item.household.ownerId,
              createdAt: item.household.createdAt,
            ),
            role: item.role,
          )
        else
          item,
    ];

    final db = ref.read(appDatabaseProvider);
    if (db != null) {
      await _cacheHouseholds(db, user.id, updatedList);
    }

    state = HouseholdState(
      households: updatedList,
      activeHouseholdId: state.activeHouseholdId,
      isLoading: false,
    );
    return newCode;
  }

  /// Leaves the active household (non-owners only) and returns whether another household remains.
  Future<bool> leaveActiveHousehold() async {
    final user = ref.read(currentAuthUserProvider);
    final active = state.activeHousehold;
    if (user == null || active == null) {
      throw const HouseholdFailure('No hay un hogar activo seleccionado.');
    }
    if (active.role == HouseholdRole.owner) {
      throw const HouseholdFailure(
        'El propietario no puede abandonar el hogar. Debes eliminar el hogar primero.',
      );
    }

    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      throw const HouseholdFailure(
        'Se requiere conexión a internet para abandonar el hogar.',
      );
    }

    await ref
        .read(householdGatewayProvider)
        .leaveHousehold(householdId: active.household.id, userId: user.id);

    final remaining = state.households
        .where((h) => h.household.id != active.household.id)
        .toList();
    final nextActiveId =
        remaining.isNotEmpty ? remaining.first.household.id : null;

    await ref
        .read(activeHouseholdStoreProvider)
        .saveActiveHouseholdId(nextActiveId);

    final db = ref.read(appDatabaseProvider);
    if (db != null) {
      await _cacheHouseholds(db, user.id, remaining);
    }

    state = HouseholdState(
      households: remaining,
      activeHouseholdId: nextActiveId,
      isLoading: false,
    );
    return remaining.isNotEmpty;
  }

  /// Deletes the active household (owner only) and returns whether another household remains.
  Future<bool> deleteActiveHousehold() async {
    final user = ref.read(currentAuthUserProvider);
    final active = state.activeHousehold;
    if (user == null || active == null) {
      throw const HouseholdFailure('No hay un hogar activo seleccionado.');
    }
    if (active.role != HouseholdRole.owner) {
      throw const HouseholdFailure(
        'Solo el propietario puede eliminar el hogar.',
      );
    }

    final online = await ref.read(connectivityMonitorProvider).isOnline();
    if (!online) {
      throw const HouseholdFailure(
        'Se requiere conexión a internet para eliminar el hogar.',
      );
    }

    await ref
        .read(householdGatewayProvider)
        .deleteHousehold(active.household.id);

    final remaining = state.households
        .where((h) => h.household.id != active.household.id)
        .toList();
    final nextActiveId =
        remaining.isNotEmpty ? remaining.first.household.id : null;

    await ref
        .read(activeHouseholdStoreProvider)
        .saveActiveHouseholdId(nextActiveId);

    final db = ref.read(appDatabaseProvider);
    if (db != null) {
      await _cacheHouseholds(db, user.id, remaining);
    }

    state = HouseholdState(
      households: remaining,
      activeHouseholdId: nextActiveId,
      isLoading: false,
    );
    return remaining.isNotEmpty;
  }

  /// Switches the active household and persists the new choice.
  Future<void> switchHousehold(String householdId) async {
    if (!state.households.any((item) => item.household.id == householdId)) {
      return;
    }

    await ref
        .read(activeHouseholdStoreProvider)
        .saveActiveHouseholdId(householdId);

    state = HouseholdState(
      households: state.households,
      activeHouseholdId: householdId,
      isLoading: false,
    );
  }

  Future<void> _cacheHouseholds(
    AppDatabase db,
    String userId,
    List<UserHousehold> households,
  ) {
    return db.replaceHouseholds(
      userId,
      [
        for (final item in households)
          CachedHouseholdsCompanion.insert(
            userId: userId,
            householdId: item.household.id,
            name: item.household.name,
            inviteCode: item.household.inviteCode,
            ownerId: item.household.ownerId,
            role: item.role.dbValue,
            createdAt: Value(item.household.createdAt),
          ),
      ],
    );
  }

  Future<List<UserHousehold>> _readCachedHouseholds(
    AppDatabase db,
    String userId,
  ) async {
    final rows = await db.getHouseholdsForUser(userId);
    return [
      for (final row in rows)
        UserHousehold(
          household: Household(
            id: row.householdId,
            name: row.name,
            inviteCode: row.inviteCode,
            ownerId: row.ownerId,
            createdAt: row.createdAt,
          ),
          role: HouseholdRole.fromString(row.role),
        ),
    ];
  }
}

final householdControllerProvider =
    NotifierProvider<HouseholdController, HouseholdState>(
  HouseholdController.new,
);
