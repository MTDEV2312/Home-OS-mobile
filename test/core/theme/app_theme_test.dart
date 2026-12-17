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
}
