import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/trustlens_theme.dart';
import '../widgets/mascot_avatar.dart';

class TipsScreen extends StatelessWidget {
  const TipsScreen({super.key});

  static const _tips = <(IconData, String, String, Color)>[
    (
      Icons.timer_rounded,
      'Panic & Urgency Triggers',
      'Scammers scream "Account blocked today!" or "Final notice in 2 hours!" to stop you from thinking clearly. Always pause and verify through the official app.',
      TrustLensColors.danger,
    ),
    (
      Icons.link_off_rounded,
      'Masked & Shortened Links',
      'Links like bit.ly, cutt.ly, or raw IP addresses (http://192.168...) hide where you are really going. Banks almost never ask you to verify KYC over shortened links.',
      TrustLensColors.warning,
    ),
    (
      Icons.account_balance_rounded,
      'Impersonating Trusted Brands',
      'Fake SBI, PayPal, USPS, or government messages copy real logos and sender names. Check the full email domain or call the official number printed on your card.',
      TrustLensColors.honeyGold,
    ),
    (
      Icons.image_search_rounded,
      'Spotting Edited Screenshots',
      'Look for mismatched fonts, uneven spacing, or weird background fuzziness. TrustLens uses Error Level Analysis (ELA) to expose hidden editing regions.',
      TrustLensColors.safe,
    ),
    (
      Icons.mic_external_on_rounded,
      'Voice & Video Deepfakes (Coming Soon)',
      'AI clones can copy a relative\'s voice or face. Agree on a secret family safe-word before sending money after an urgent call or video message.',
      TrustLensColors.comingSoon,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const MascotAvatar(mood: MascotMood.detective, size: 78, showBorder: true),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'How to Spot Scams',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Quick detective clues to stay one step ahead of scammers.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              for (final (icon, title, body, color) in _tips)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: TrustLensColors.cardSurface.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: color.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: color.withValues(alpha: 0.16),
                        child: Icon(icon, color: color, size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: GoogleFonts.fredoka(
                                fontSize: 17,
                                color: TrustLensColors.textLight,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              body,
                              style: GoogleFonts.nunito(
                                fontSize: 13.5,
                                color: TrustLensColors.textLavender,
                                fontWeight: FontWeight.w600,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
