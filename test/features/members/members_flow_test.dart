import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/auth/auth_gateway.dart';
import 'package:home_os_mobile/features/households/household_gateway.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:home_os_mobile/main.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_auth_gateway.dart';
import '../../helpers/fake_household_gateway.dart';

final _sampleAvatarPngBytes = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _FakeHttpOverrides extends HttpOverrides {
  _FakeHttpOverrides(this.handler);

  final ({int statusCode, List<int> bytes}) Function(Uri url) handler;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _FakeHttpClient(handler);
}

class _FakeHttpClient implements HttpClient {
  _FakeHttpClient(this.handler);

  final ({int statusCode, List<int> bytes}) Function(Uri url) handler;

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    final res = handler(url);
    return _FakeHttpClientRequest(statusCode: res.statusCode, bytes: res.bytes);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientRequest implements HttpClientRequest {
  _FakeHttpClientRequest({required this.statusCode, required this.bytes});

  final int statusCode;
  final List<int> bytes;

  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  @override
  Future<HttpClientResponse> close() async =>
      _FakeHttpClientResponse(statusCode: statusCode, bytes: bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _FakeHttpClientResponse({required this.statusCode, required this.bytes});

  @override
  final int statusCode;
  final List<int> bytes;

  @override
  int get contentLength => bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.value(bytes).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAvatarFilePicker implements AvatarFilePicker {
  @override
  Future<PickedAvatarFile?> pickAvatar() async {
    return PickedAvatarFile(
      name: 'ana.png',
      bytes: _sampleAvatarPngBytes,
      contentType: 'image/png',
    );
  }
}

class _FakeSettingsGateway extends EmptySettingsGateway {
  UserAvatarInfo currentAvatar = const UserAvatarInfo();

  @override
  UserAvatarInfo readCurrentAvatar() => currentAvatar;

  @override
  Future<UserAvatarInfo> uploadAvatar({
    required String userId,
    required PickedAvatarFile file,
    String? previousKey,
  }) async {
    currentAvatar = const UserAvatarInfo(
      avatarUrl: 'https://cdn.example.invalid/ana.png',
      avatarKey: 'user-1/ana.png',
    );
    return currentAvatar;
  }

  @override
  Future<void> deleteAvatar({String? avatarKey}) async {
    currentAvatar = const UserAvatarInfo();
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

  testWidgets(
    'hides management actions for regular members and protects the household owner',
    (tester) async {
      const members = [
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
          role: HouseholdRole.admin,
          name: 'Sofía Admin',
          email: 'sofia@test.invalid',
        ),
        HouseholdMemberDetails(
          memberId: 'mem-3',
          userId: 'user-3',
          role: HouseholdRole.member,
          name: 'Luis Miembro',
          email: 'luis@test.invalid',
        ),
      ];

      final memberAuthGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-3',
          email: 'luis@test.invalid',
          name: 'Luis Miembro',
        ),
      );
      final memberHouseholdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.member,
          ),
        ],
        membersByHousehold: const {'hh-1': members},
      );
      addTearDown(memberAuthGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authGatewayProvider.overrideWithValue(memberAuthGateway),
            householdGatewayProvider.overrideWithValue(memberHouseholdGateway),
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

      expect(find.text('Ana Terán'), findsOneWidget);
      expect(find.text('Sofía Admin'), findsOneWidget);
      expect(find.text('Luis Miembro'), findsOneWidget);

      for (final userId in ['user-1', 'user-2', 'user-3']) {
        expect(
          find.byKey(Key('member_role_selector_$userId')),
          findsNothing,
        );
        expect(find.byKey(Key('remove_member_$userId')), findsNothing);
      }

      final adminAuthGateway = FakeAuthGateway(
        initialUser: const AuthUser(
          id: 'user-2',
          email: 'sofia@test.invalid',
          name: 'Sofía Admin',
        ),
      );
      final adminHouseholdGateway = FakeHouseholdGateway(
        households: const [
          UserHousehold(
            household: Household(
              id: 'hh-1',
              name: 'Casa Norte',
              inviteCode: 'NORTE123',
              ownerId: 'user-1',
            ),
            role: HouseholdRole.admin,
          ),
        ],
        membersByHousehold: const {'hh-1': members},
      );
      addTearDown(adminAuthGateway.dispose);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authGatewayProvider.overrideWithValue(adminAuthGateway),
            householdGatewayProvider.overrideWithValue(adminHouseholdGateway),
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
        find.byKey(const Key('member_role_selector_user-3')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('remove_member_user-3')), findsOneWidget);

      expect(find.byKey(const Key('member_role_selector_user-1')), findsNothing);
      expect(find.byKey(const Key('remove_member_user-1')), findsNothing);
      expect(find.byKey(const Key('member_role_selector_user-2')), findsNothing);
      expect(find.byKey(const Key('remove_member_user-2')), findsNothing);
    },
  );

  testWidgets(
    'displays profile photos for all household members with initials fallback and reflects own avatar upload and deletion from settings',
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
              avatarUrl: 'https://cdn.example.invalid/luis.png',
            ),
            HouseholdMemberDetails(
              memberId: 'mem-3',
              userId: 'user-3',
              role: HouseholdRole.member,
              name: 'Carla Ruiz',
              email: 'carla@test.invalid',
              avatarUrl: 'https://cdn.example.invalid/broken.png',
            ),
          ],
        },
      );
      final settingsGateway = _FakeSettingsGateway();
      final avatarPicker = _FakeAvatarFilePicker();
      addTearDown(authGateway.dispose);

      await HttpOverrides.runWithHttpOverrides(
        () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                authGatewayProvider.overrideWithValue(authGateway),
                householdGatewayProvider.overrideWithValue(householdGateway),
                activeHouseholdStoreProvider.overrideWithValue(
                  InMemoryActiveHouseholdStore('hh-1'),
                ),
                settingsGatewayProvider.overrideWithValue(settingsGateway),
                avatarFilePickerProvider.overrideWithValue(avatarPicker),
              ],
              child: const HomeOsApp(),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.byKey(const Key('open_members_button')));
          await tester.pumpAndSettle();

          // user-1: no avatar -> initials AT
          expect(
            find.byKey(const Key('member_avatar_initials_user-1')),
            findsOneWidget,
          );
          expect(find.text('AT'), findsOneWidget);

          // user-2: valid network avatar -> image shown, no initials
          final luisImg = tester.widget<Image>(
            find.byKey(const Key('member_avatar_network_user-2')),
          );
          expect(
            (luisImg.image as NetworkImage).url,
            'https://cdn.example.invalid/luis.png',
          );
          expect(
            find.byKey(const Key('member_avatar_initials_user-2')),
            findsNothing,
          );

          // user-3: 404 network avatar -> initials fallback CR
          expect(
            find.byKey(const Key('member_avatar_initials_user-3')),
            findsOneWidget,
          );
          expect(find.text('CR'), findsOneWidget);

          // Upload own avatar from Settings and verify immediate reflection in Members
          await tester.tap(find.byIcon(Icons.arrow_back));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('open_settings_button')));
          await tester.pumpAndSettle();

          final uploadButton = find.byKey(
            const Key('settings_upload_avatar_button'),
          );
          await tester.ensureVisible(uploadButton);
          await tester.tap(uploadButton);
          await tester.pumpAndSettle();

          await tester.tap(find.byIcon(Icons.arrow_back));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('open_members_button')));
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('member_avatar_memory_user-1')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('member_avatar_initials_user-1')),
            findsNothing,
          );

          // Delete own avatar from Settings and verify immediate fallback to initials
          await tester.tap(find.byIcon(Icons.arrow_back));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('open_settings_button')));
          await tester.pumpAndSettle();

          final deleteButton = find.byKey(
            const Key('settings_delete_avatar_button'),
          );
          await tester.ensureVisible(deleteButton);
          await tester.tap(deleteButton);
          await tester.pumpAndSettle();

          await tester.tap(find.byIcon(Icons.arrow_back));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('open_members_button')));
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('member_avatar_initials_user-1')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('member_avatar_memory_user-1')),
            findsNothing,
          );
          expect(
            find.byKey(const Key('member_avatar_network_user-1')),
            findsNothing,
          );
        },
        _FakeHttpOverrides((url) {
          if (url.path.endsWith('/broken.png')) {
            return (statusCode: 404, bytes: const <int>[]);
          }
          return (statusCode: 200, bytes: _sampleAvatarPngBytes);
        }),
      );
    },
  );
}
