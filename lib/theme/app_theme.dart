import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// Soft pastel palette for Hysab Barabar.
class AppColors {
  static const teal = Color(0xFF5FA8A0); // primary
  static const tealDeep = Color(0xFF3F8A86);
  static const periwinkle = Color(0xFF8FA6E0);
  static const sage = teal;
  static const peach = Color(0xFFF0B8A2);
  static const lavender = Color(0xFFBBAEDD);
  static const sky = Color(0xFFA9CCE3);
  static const butter = Color(0xFFF5E1A4);
  static const mist = Color(0xFFF3F6F7); // light background
  static const cream = mist;
  static const ink = Color(0xFF263238);
  static const income = Color(0xFF58B488);
  static const expense = Color(0xFFE67F86);
  static const transfer = Color(0xFF7F9BDA);
  static const people = Color(0xFFB59AD8);

  /// Header gradient (light / dark).
  static const headerLight = [Color(0xFF44A398), Color(0xFF6A80D2)];
  static const headerDark = [Color(0xFF2F6B69), Color(0xFF3E4F8C)];

  /// Pastel set used for chart slices.
  static const pastels = [
    Color(0xFF7CC4B5), Color(0xFFF2B5A0), Color(0xFFB9AEE0), Color(0xFF9CC9E8),
    Color(0xFFF4DE96), Color(0xFFE9A5C3), Color(0xFFA6D8A0), Color(0xFFD9BF9C),
    Color(0xFFF29E9E), Color(0xFF8FB0E8), Color(0xFFC8E27F), Color(0xFFC4C4D0),
  ];
}

class AppTheme {
  static ThemeData light() => _build(
        ColorScheme.fromSeed(
          seedColor: AppColors.teal,
          brightness: Brightness.light,
          primary: AppColors.teal,
          secondary: AppColors.peach,
          tertiary: AppColors.lavender,
          surface: Colors.white,
        ),
        AppColors.mist,
      );

  static ThemeData dark() => _build(
        ColorScheme.fromSeed(
          seedColor: AppColors.teal,
          brightness: Brightness.dark,
          primary: const Color(0xFF8CCFC4),
          secondary: const Color(0xFFE8B7A5),
          tertiary: const Color(0xFFC9BEE8),
          surface: const Color(0xFF20282A),
        ),
        const Color(0xFF151A1B),
      );

  static ThemeData _build(ColorScheme scheme, Color background) {
    final base = ThemeData(useMaterial3: true, colorScheme: scheme, scaffoldBackgroundColor: background);
    return base.copyWith(
      textTheme: GoogleFonts.poppinsTextTheme(base.textTheme),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w600, color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.brightness == Brightness.dark ? const Color(0xFF2E4A49) : AppColors.tealDeep,
        contentTextStyle: GoogleFonts.poppins(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
        actionTextColor: AppColors.butter,
        elevation: 6,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surface,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: GoogleFonts.poppins(color: scheme.onSurface, fontSize: 14, fontWeight: FontWeight.w500),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.brightness == Brightness.dark ? Colors.black : Colors.white,
        elevation: 4,
        shape: const CircleBorder(),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.brightness == Brightness.dark ? const Color(0xFF2A3335) : const Color(0xFFF1F4F5),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      chipTheme: base.chipTheme.copyWith(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
    );
  }
}


/// Budget progress colour by how much of the limit is used:
/// green up to 50%, yellow to 75%, orange to 95%, red above that.
Color budgetColor(double ratio) {
  final p = (ratio * 100).round();
  if (p <= 50) return AppColors.income;
  if (p <= 75) return const Color(0xFFE6C335);
  if (p <= 95) return const Color(0xFFF08A3C);
  return AppColors.expense;
}
