import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_os_mobile/core/theme/app_theme.dart';

void main() {
  test('defines light and dark color schemes matching HomeOS tokens', () {
    final light = AppTheme.light;
    expect(light.brightness, Brightness.light);
    expect(light.useMaterial3, isTrue);
    expect(light.scaffoldBackgroundColor, const Color(0xFFF5F4EF));
    expect(light.colorScheme.primary, const Color(0xFF9D9652));
    expect(light.colorScheme.onPrimary, const Color(0xFFFFFFFF));
    expect(light.colorScheme.primaryContainer, const Color(0xFFECEADB));
    expect(light.colorScheme.onPrimaryContainer, const Color(0xFF181817));
    expect(light.colorScheme.surface, const Color(0xFFFFFFFF));
    expect(light.colorScheme.onSurface, const Color(0xFF181817));
    expect(light.colorScheme.onSurfaceVariant, const Color(0xFF77766E));
    expect(light.colorScheme.outlineVariant, const Color(0xFFD9D8D0));
    expect(light.colorScheme.tertiary, const Color(0xFFBBD9DC));
    expect(light.colorScheme.error, const Color(0xFFC97963));
    expect(light.colorScheme.errorContainer, const Color(0xFFF9EDE9));

    final dark = AppTheme.dark;
    expect(dark.brightness, Brightness.dark);
    expect(dark.useMaterial3, isTrue);
    expect(dark.scaffoldBackgroundColor, const Color(0xFF151613));
    expect(dark.colorScheme.primary, const Color(0xFFB1A75D));
    expect(dark.colorScheme.onPrimary, const Color(0xFF151613));
    expect(dark.colorScheme.primaryContainer, const Color(0xFF2A2B1F));
    expect(dark.colorScheme.onPrimaryContainer, const Color(0xFFF1F0E9));
    expect(dark.colorScheme.surface, const Color(0xFF1D1E1A));
    expect(dark.colorScheme.onSurface, const Color(0xFFF1F0E9));
    expect(dark.colorScheme.onSurfaceVariant, const Color(0xFFA8A79F));
    expect(dark.colorScheme.outlineVariant, const Color(0xFF34352F));
    expect(dark.colorScheme.tertiary, const Color(0xFF76999E));
    expect(dark.colorScheme.error, const Color(0xFFB86E5A));
    expect(dark.colorScheme.errorContainer, const Color(0xFF252620));
  });

  test(
    'configures bottom navigation bar theme tokens consistently for both light and dark HomeOS palettes',
    () {
      final lightNav = AppTheme.light.navigationBarTheme;
      expect(lightNav.height, 64);
      expect(lightNav.elevation, 0);
      expect(lightNav.backgroundColor, const Color(0xFFFFFFFF));
      expect(lightNav.surfaceTintColor, Colors.transparent);
      expect(lightNav.indicatorColor, const Color(0xFFECEADB));
      expect(
        lightNav.labelBehavior,
        NavigationDestinationLabelBehavior.alwaysShow,
      );
      expect(
        lightNav.iconTheme?.resolve({WidgetState.selected})?.color,
        const Color(0xFF9D9652),
      );
      expect(
        lightNav.iconTheme?.resolve({})?.color,
        const Color(0xFF77766E),
      );
      expect(
        lightNav.labelTextStyle?.resolve({WidgetState.selected})?.color,
        const Color(0xFF181817),
      );
      expect(
        lightNav.labelTextStyle?.resolve({WidgetState.selected})?.fontWeight,
        FontWeight.w600,
      );
      expect(
        lightNav.labelTextStyle?.resolve({})?.color,
        const Color(0xFF77766E),
      );

      final darkNav = AppTheme.dark.navigationBarTheme;
      expect(darkNav.height, 64);
      expect(darkNav.elevation, 0);
      expect(darkNav.backgroundColor, const Color(0xFF1D1E1A));
      expect(darkNav.surfaceTintColor, Colors.transparent);
      expect(darkNav.indicatorColor, const Color(0xFF2A2B1F));
      expect(
        darkNav.labelBehavior,
        NavigationDestinationLabelBehavior.alwaysShow,
      );
      expect(
        darkNav.iconTheme?.resolve({WidgetState.selected})?.color,
        const Color(0xFFB1A75D),
      );
      expect(
        darkNav.iconTheme?.resolve({})?.color,
        const Color(0xFFA8A79F),
      );
      expect(
        darkNav.labelTextStyle?.resolve({WidgetState.selected})?.color,
        const Color(0xFFF1F0E9),
      );
      expect(
        darkNav.labelTextStyle?.resolve({})?.color,
        const Color(0xFFA8A79F),
      );
    },
  );
}
