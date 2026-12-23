import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Material 3 light and dark themes matching HomeOS web design tokens.
class AppTheme {
  const AppTheme._();

  static ThemeData get light => _buildTheme(
        scaffoldBackground: const Color(0xFFF5F4EF),
        colorScheme: const ColorScheme(
          brightness: Brightness.light,
          primary: Color(0xFF9D9652),
          onPrimary: Color(0xFFFFFFFF),
          primaryContainer: Color(0xFFECEADB),
          onPrimaryContainer: Color(0xFF181817),
          secondary: Color(0xFF77766E),
          onSecondary: Color(0xFFFFFFFF),
          tertiary: Color(0xFFBBD9DC),
          onTertiary: Color(0xFF181817),
          error: Color(0xFFC97963),
          onError: Color(0xFFFFFFFF),
          errorContainer: Color(0xFFF9EDE9),
          surface: Color(0xFFFFFFFF),
          onSurface: Color(0xFF181817),
          onSurfaceVariant: Color(0xFF77766E),
          surfaceContainer: Color(0xFFECEADB),
          surfaceContainerHigh: Color(0xFFE5DCC8),
          outline: Color(0xFF77766E),
          outlineVariant: Color(0xFFD9D8D0),
        ),
      );

  static ThemeData get dark => _buildTheme(
        scaffoldBackground: const Color(0xFF151613),
        colorScheme: const ColorScheme(
          brightness: Brightness.dark,
          primary: Color(0xFFB1A75D),
          onPrimary: Color(0xFF151613),
          primaryContainer: Color(0xFF2A2B1F),
          onPrimaryContainer: Color(0xFFF1F0E9),
          secondary: Color(0xFFA8A79F),
          onSecondary: Color(0xFF151613),
          tertiary: Color(0xFF76999E),
          onTertiary: Color(0xFF151613),
          error: Color(0xFFB86E5A),
          onError: Color(0xFFFFFFFF),
          errorContainer: Color(0xFF252620),
          surface: Color(0xFF1D1E1A),
          onSurface: Color(0xFFF1F0E9),
          onSurfaceVariant: Color(0xFFA8A79F),
          surfaceContainer: Color(0xFF252620),
          surfaceContainerHigh: Color(0xFF2A2B1F),
          outline: Color(0xFFA8A79F),
          outlineVariant: Color(0xFF34352F),
        ),
      );

  static ThemeData _buildTheme({
    required Color scaffoldBackground,
    required ColorScheme colorScheme,
  }) {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: scaffoldBackground,
      colorScheme: colorScheme,
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        elevation: 0,
        backgroundColor: colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colorScheme.primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: isSelected
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final isSelected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected
                ? colorScheme.onSurface
                : colorScheme.onSurfaceVariant,
          );
        }),
      ),
    );
  }

  /// Applies the HomeOS `Manrope` typography to [base] for runtime builds.
  static ThemeData withGoogleFonts(ThemeData base) {
    return base.copyWith(
      textTheme: GoogleFonts.manropeTextTheme(base.textTheme),
    );
  }
}
