import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/trustlens_theme.dart';

/// Cheerful honey-gold primary CTA button matching the companion mockup.
class HoneyButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool loading;
  final bool fullWidth;

  const HoneyButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.loading = false,
    this.fullWidth = true,
  });

  @override
  Widget build(BuildContext context) {
    final content = loading
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: TrustLensColors.inkDark,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: TrustLensColors.inkDark),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: GoogleFonts.fredoka(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w600,
                  color: TrustLensColors.inkDark,
                ),
              ),
            ],
          );

    return SizedBox(
      width: fullWidth ? double.infinity : null,
      height: 50,
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: TrustLensColors.honeyGold,
          disabledBackgroundColor:
              TrustLensColors.honeyGold.withValues(alpha: 0.55),
          foregroundColor: TrustLensColors.inkDark,
          elevation: 4,
          shadowColor: TrustLensColors.honeyGoldShadow.withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 22),
        ),
        child: content,
      ),
    );
  }
}
