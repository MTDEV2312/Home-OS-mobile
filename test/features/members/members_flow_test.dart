import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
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
    _currentUser = AuthUser(id: 'user-1', email: email);
    _controller.add(_currentUser);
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
  FakeHouseholdGateway({
    List<UserHousehold> households = const [],
    Map<String, List<HouseholdMemberDetails>> membersByHousehold = const {},
  })  : _households = List.of(households),
        _membersByHousehold = {
          for (final entry in membersByHousehold.entries)
            entry.key: List.of(entry.value),
        };

  final List<UserHousehold> _households;
  final Map<String, List<HouseholdMemberDetails>> _membersByHousehold;
  int updateRoleCalls = 0;
  int removeMemberCalls = 0;

  @override
  Future<List<UserHousehold>> getUserHouseholds(String userId) async {
    return List.of(_households);
  }

  @override
  Future<UserHousehold> createHousehold({
    required String name,
    required String userId,
  }) async {
    final created = UserHousehold(
      household: Household(
        id: 'hh-${_households.length + 1}',
        name: name,
        inviteCode: 'CODE000${_households.length + 1}',
        ownerId: userId,
      ),
      role: HouseholdRole.owner,
    );
    _households.add(created);
    return created;
  }

  @override
  Future<List<HouseholdMemberDetails>> getHouseholdMembers(
    String householdId,
  ) async {
    return List.of(_membersByHousehold[householdId] ?? const []);
  }

  @override
  Future<void> updateMemberRole({
    required String householdId,
    required String userId,
    required HouseholdRole newRole,
  }) async {
    updateRoleCalls += 1;
    final list = _membersByHousehold[householdId];
    if (list == null) return;
    _membersByHousehold[householdId] = [
      for (final m in list)
        if (m.userId == userId)
          HouseholdMemberDetails(
            memberId: m.memberId,
            userId: m.userId,
            role: newRole,
            name: m.name,
            email: m.email,
            joinedAt: m.joinedAt,
            avatarUrl: m.avatarUrl,
          )
        else
          m,
    ];
  }

  @override
  Future<void> removeMember({
    required String householdId,
    required String userId,
  }) async {
    removeMemberCalls += 1;
    final list = _membersByHousehold[householdId];
    if (list == null) return;
    _membersByHousehold[householdId] = [
      for (final m in list)
        if (m.userId != userId) m,
    ];
  }
}

void main() {
  testWidgets(
    'navigates to members screen and lists active household members with name, email, and role',
    (tester) async {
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
        membersByHousehold: const {
          'hh-1': [
            HouseholdMemberDetails(
              memberId: 'mem-1',
              userId: 'user-1',
              role: HouseholdRole.owner,
              name: 'Ana Terán',
              email: 'ana@test.invalid',
            ),
            HouseholdMemberDetails(
              memberId: 'mem-2',
              userId: 'user-2',
              role: HouseholdRole.member,
              name: 'Luis Gómez',
              email: 'luis@test.invalid',
            ),
          ],
        },
      );
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_members_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('members_screen')), findsOneWidget);
      expect(find.text('Miembros'), findsOneWidget);
      expect(find.text('Ana Terán'), findsOneWidget);
      expect(find.text('ana@test.invalid'), findsOneWidget);
      expect(find.text('Propietario'), findsOneWidget);
      expect(find.text('Luis Gómez'), findsOneWidget);
      expect(find.text('luis@test.invalid'), findsOneWidget);
      expect(find.text('Miembro'), findsOneWidget);
    },
  );

  testWidgets(
    'opens invite dialog showing code, copies it to clipboard, and toggles QR view',
    (tester) async {
      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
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
        membersByHousehold: const {
          'hh-1': [
            HouseholdMemberDetails(
              memberId: 'mem-1',
              userId: 'user-1',
              role: HouseholdRole.owner,
              name: 'Ana Terán',
              email: 'ana@test.invalid',
            ),
          ],
        },
      );
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_members_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('invite_member_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('invite_dialog')), findsOneWidget);
      expect(find.text('NORTE123'), findsOneWidget);

      await tester.tap(find.byKey(const Key('copy_invite_code_button')));
      await tester.pumpAndSettle();

      expect(copiedText, 'NORTE123');
      expect(find.text('Código copiado.'), findsOneWidget);
      expect(find.byKey(const Key('invite_qr_view')), findsNothing);

      await tester.tap(find.byKey(const Key('toggle_invite_qr_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('invite_qr_view')), findsOneWidget);
      expect(find.text('Ocultar QR'), findsOneWidget);

      await tester.tap(find.byKey(const Key('toggle_invite_qr_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('invite_qr_view')), findsNothing);
    },
  );

  testWidgets(
    'allows owner or admin to change a non-owner member role between admin and member',
    (tester) async {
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
        membersByHousehold: const {
          'hh-1': [
            HouseholdMemberDetails(
              memberId: 'mem-1',
              userId: 'user-1',
              role: HouseholdRole.owner,
              name: 'Ana Terán',
              email: 'ana@test.invalid',
            ),
            HouseholdMemberDetails(
              memberId: 'mem-2',
              userId: 'user-2',
              role: HouseholdRole.member,
              name: 'Luis Gómez',
              email: 'luis@test.invalid',
            ),
          ],
        },
      );
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_members_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('member_role_selector_user-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('member_role_selector_user-1')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('member_role_selector_user-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Administrador').last);
      await tester.pumpAndSettle();

      expect(householdGateway.updateRoleCalls, 1);
      expect(find.text('Administrador'), findsOneWidget);

      await tester.tap(find.byKey(const Key('member_role_selector_user-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Miembro').last);
      await tester.pumpAndSettle();

      expect(householdGateway.updateRoleCalls, 2);
      expect(find.text('Miembro'), findsOneWidget);
    },
  );

  testWidgets(
    'allows owner or admin to remove a non-owner member after confirmation',
    (tester) async {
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
        membersByHousehold: const {
          'hh-1': [
            HouseholdMemberDetails(
              memberId: 'mem-1',
              userId: 'user-1',
              role: HouseholdRole.owner,
              name: 'Ana Terán',
              email: 'ana@test.invalid',
            ),
            HouseholdMemberDetails(
              memberId: 'mem-2',
              userId: 'user-2',
              role: HouseholdRole.member,
              name: 'Luis Gómez',
              email: 'luis@test.invalid',
            ),
          ],
        },
      );
      addTearDown(authGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(authGateway),
            householdGatewayProvider.overrideWithValue(householdGateway),
            activeHouseholdStoreProvider.overrideWithValue(
              InMemoryActiveHouseholdStore('hh-1'),
            ),
          ],
          child: const HomeOsApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_members_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('remove_member_user-2')), findsOneWidget);
      expect(find.byKey(const Key('remove_member_user-1')), findsNothing);

      await tester.tap(find.byKey(const Key('remove_member_user-2')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('confirm_remove_member_dialog')),
        findsOneWidget,
      );
      expect(householdGateway.removeMemberCalls, 0);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(householdGateway.removeMemberCalls, 0);
      expect(find.text('Luis Gómez'), findsOneWidget);

      await tester.tap(find.byKey(const Key('remove_member_user-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_remove_member_button')));
      await tester.pumpAndSettle();

      expect(householdGateway.removeMemberCalls, 1);
      expect(find.text('Luis Gómez'), findsNothing);
      expect(find.text('Ana Terán'), findsOneWidget);
    },
  );
}
