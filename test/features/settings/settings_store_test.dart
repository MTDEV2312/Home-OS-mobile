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
}
