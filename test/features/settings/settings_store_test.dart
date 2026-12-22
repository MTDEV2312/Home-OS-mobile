import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/features/settings/settings_gateway.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'persists and restores theme mode and per-user notification preferences in local store',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = SharedPreferencesSettingsStore(prefs);

      expect(await store.readThemePreference(), AppThemePreference.system);
      expect(
        (await store.readThemePreference()).themeMode,
        ThemeMode.system,
      );
      expect(await store.readNotificationPreferences('user-1'), isNull);

      await store.saveThemePreference(AppThemePreference.dark);
      expect(await store.readThemePreference(), AppThemePreference.dark);
      expect((await store.readThemePreference()).themeMode, ThemeMode.dark);

      await store.saveThemePreference(AppThemePreference.light);
      expect(await store.readThemePreference(), AppThemePreference.light);
      expect((await store.readThemePreference()).themeMode, ThemeMode.light);

      const user1Prefs = NotificationPreferences(
        tasks: false,
        expenses: true,
        maintenance: false,
        shopping: true,
      );
      await store.saveNotificationPreferences('user-1', user1Prefs);
      expect(await store.readNotificationPreferences('user-1'), user1Prefs);
      expect(await store.readNotificationPreferences('user-2'), isNull);

      await prefs.setString('homeos_notif_prefs_user-bad', '{not-json');
      expect(await store.readNotificationPreferences('user-bad'), isNull);

      final partial = NotificationPreferences.fromJson(const {'shopping': true});
      expect(partial.tasks, isTrue);
      expect(partial.expenses, isTrue);
      expect(partial.maintenance, isTrue);
      expect(partial.shopping, isTrue);

      final memoryStore = InMemorySettingsPreferencesStore();
      expect(
        await memoryStore.readThemePreference(),
        AppThemePreference.system,
      );
      await memoryStore.saveThemePreference(AppThemePreference.dark);
      expect(await memoryStore.readThemePreference(), AppThemePreference.dark);
      await memoryStore.saveNotificationPreferences('user-a', user1Prefs);
      expect(
        await memoryStore.readNotificationPreferences('user-a'),
        user1Prefs,
      );
      expect(await memoryStore.readNotificationPreferences('user-b'), isNull);
    },
  );

  test(
    'validates avatar image type, 5MB limit, safe storage path, and extracts legacy or public avatar keys',
    () {
      final validFile = PickedAvatarFile(
        name: 'foto.PNG',
        bytes: Uint8List.fromList([1, 2, 3]),
        contentType: 'image/png',
      );
      expect(
        buildSafeAvatarStoragePath(
          userId: 'user-1',
          file: validFile,
          timestampMs: 1700000000,
        ),
        'user-1/avatar_1700000000.png',
      );

      final pdfFile = PickedAvatarFile(
        name: 'doc.pdf',
        bytes: Uint8List.fromList([1, 2, 3]),
        contentType: 'application/pdf',
      );
      expect(
        () => buildSafeAvatarStoragePath(
          userId: 'user-1',
          file: pdfFile,
          timestampMs: 1700000000,
        ),
        throwsA(
          isA<SettingsFailure>().having(
            (e) => e.message,
            'message',
            'Por favor selecciona una imagen válida.',
          ),
        ),
      );

      final oversized = PickedAvatarFile(
        name: 'huge.jpg',
        bytes: Uint8List(maxAvatarSizeBytes + 1),
        contentType: 'image/jpeg',
      );
      expect(
        () => buildSafeAvatarStoragePath(
          userId: 'user-1',
          file: oversized,
          timestampMs: 1700000000,
        ),
        throwsA(
          isA<SettingsFailure>().having(
            (e) => e.message,
            'message',
            'La imagen debe pesar menos de 5MB.',
          ),
        ),
      );

      final traversalName = PickedAvatarFile(
        name: '../evil.png',
        bytes: Uint8List.fromList([1, 2, 3]),
        contentType: 'image/png',
      );
      expect(
        () => buildSafeAvatarStoragePath(
          userId: 'user-1',
          file: traversalName,
          timestampMs: 1700000000,
        ),
        throwsA(
          isA<SettingsFailure>().having(
            (e) => e.message,
            'message',
            'Ruta de archivo inválida.',
          ),
        ),
      );

      expect(
        () => buildSafeAvatarStoragePath(
          userId: '../admin',
          file: validFile,
          timestampMs: 1700000000,
        ),
        throwsA(
          isA<SettingsFailure>().having(
            (e) => e.message,
            'message',
            'Ruta de archivo inválida.',
          ),
        ),
      );

      expect(
        extractKeyFromAvatarUrl(
          'https://demo.supabase.co/storage/v1/object/public/avatars/user-1/avatar_123.jpg',
        ),
        'user-1/avatar_123.jpg',
      );
      expect(
        extractKeyFromAvatarUrl(
          'https://cdn.example/objects/user-1/old%20pic.png',
        ),
        'user-1/old pic.png',
      );
      expect(
        extractKeyFromAvatarUrl(
          'https://demo.supabase.co/storage/v1/object/public/avatars/../secret.jpg',
        ),
        isNull,
      );
      expect(extractKeyFromAvatarUrl(null), isNull);
      expect(extractKeyFromAvatarUrl(''), isNull);
    },
  );
}
