import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../models/scan_models.dart';
import '../theme/trustlens_theme.dart';
import '../widgets/confetti_backdrop.dart';
import '../widgets/verdict_card.dart';

/// Dedicated Mobile Result / Verdict page matching the companion mockup.
class ResultScreen extends StatelessWidget {
  final ScanResult result;

  const ResultScreen({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TrustLensColors.bgTop,
      appBar: AppBar(
        backgroundColor: TrustLensColors.navBar,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'Result / Verdict',
          style: GoogleFonts.fredoka(
            fontSize: 19,
            fontWeight: FontWeight.w600,
            color: TrustLensColors.textLight,
          ),
        ),
      ),
      body: ConfettiBackdrop(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: VerdictCard(
              result: result,
              mobileHeroStyle: true,
              onScanAnother: () => Navigator.of(context).pop(),
            ),
          ),
        ),
      ),
    );
  }
}
