import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

class TrustLensColors {
  // Exact twilight purple companion palette
  static const Color bgTop = Color(0xFF2D1B4E);
  static const Color bgBottom = Color(0xFF1C1036);
  static const Color navBar = Color(0xFF261642);
  static const Color cardSurface = Color(0xFF3A255E);
  static const Color cardSurfaceLight = Color(0xFF473070);
  static const Color cardBorder = Color(0xFF6B4FA0);

  // Warm cream paper ticket cards
  static const Color cream = Color(0xFFFFF8E7);
  static const Color creamBorder = Color(0xFFD7C298);
  static const Color inkDark = Color(0xFF2D1B4E);
  static const Color inkMuted = Color(0xFF5D4B7A);

  // Friendly accent & status colors
  static const Color honeyGold = Color(0xFFF9D15B);
  static const Color honeyGoldShadow = Color(0xFFD4A72C);
  static const Color textLight = Color(0xFFFBF8FF);
  static const Color textLavender = Color(0xFFCBBCE8);

  static const Color danger = Color(0xFFEF6451);
  static const Color dangerDeep = Color(0xFFD93F3F);
  static const Color warning = Color(0xFFFBBF24);
  static const Color safe = Color(0xFF34D399);
  static const Color safeDeep = Color(0xFF10B981);
  static const Color comingSoon = Color(0xFF94A3B8);

  static Color forRisk(String riskLevel) {
    switch (riskLevel.toLowerCase()) {
      case 'high':
        return danger;
      case 'medium':
        return warning;
      default:
        return safe;
    }
  }
}

ThemeData buildTrustLensTheme() {
  final baseText = GoogleFonts.nunitoTextTheme(ThemeData.dark().textTheme);
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: TrustLensColors.bgTop,
    colorScheme: const ColorScheme.dark(
      primary: TrustLensColors.honeyGold,
      onPrimary: TrustLensColors.inkDark,
      secondary: TrustLensColors.cardSurfaceLight,
      surface: TrustLensColors.cardSurface,
      onSurface: TrustLensColors.textLight,
      error: TrustLensColors.danger,
    ),
    textTheme: baseText.copyWith(
      displaySmall: GoogleFonts.fredoka(
        color: TrustLensColors.textLight,
        fontWeight: FontWeight.w600,
        height: 1.15,
      ),
      headlineMedium: GoogleFonts.fredoka(
        color: TrustLensColors.textLight,
        fontWeight: FontWeight.w600,
        height: 1.2,
      ),
      titleLarge: GoogleFonts.fredoka(
        color: TrustLensColors.textLight,
        fontWeight: FontWeight.w600,
      ),
      titleMedium: GoogleFonts.nunito(
        color: TrustLensColors.textLight,
        fontWeight: FontWeight.w700,
      ),
      bodyMedium: GoogleFonts.nunito(
        color: TrustLensColors.textLavender,
        fontWeight: FontWeight.w600,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: TrustLensColors.cardSurfaceLight,
      contentTextStyle: GoogleFonts.nunito(color: TrustLensColors.textLight),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
