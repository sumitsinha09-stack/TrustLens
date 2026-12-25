import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../models/scan_models.dart';
import '../theme/trustlens_theme.dart';
import 'honey_button.dart';
import 'mascot_avatar.dart';
import 'risk_gauge.dart';

/// Friendly companion Result / Verdict card shared by Web right-column and Mobile verdict screen.
class VerdictCard extends StatefulWidget {
  final ScanResult result;
  final VoidCallback onScanAnother;
  final bool mobileHeroStyle;

  const VerdictCard({
    super.key,
    required this.result,
    required this.onScanAnother,
    this.mobileHeroStyle = false,
  });

  @override
  State<VerdictCard> createState() => _VerdictCardState();
}

class _VerdictCardState extends State<VerdictCard> {
  bool _showEla = true;

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final riskColor = TrustLensColors.forRisk(r.riskLevel);
    final mood = r.isThreat
        ? MascotMood.alert
        : r.isMedium
            ? MascotMood.detective
            : MascotMood.safe;

    final badgeText = r.isThreat
        ? (r.verdict == 'tampered' ? 'EDITED!' : 'SCAM ALERT!')
        : r.isMedium
            ? 'HEADS UP!'
            : 'ALL CLEAR!';

    final isImage = r.modality == 'image_tampering';
    final elaBytes = r.elaBytes;

    return Container(
      padding: EdgeInsets.all(widget.mobileHeroStyle ? 20 : 24),
      decoration: BoxDecoration(
        color: TrustLensColors.cardSurface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: riskColor.withValues(alpha: 0.45),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.mobileHeroStyle) ...[
            Center(child: MascotAvatar(mood: mood, size: 120, showBorder: true)),
            const SizedBox(height: 12),
            Center(child: RiskGauge(score: r.threatScore, riskLevel: r.riskLevel, size: 138)),
            const SizedBox(height: 12),
            Text(
              r.friendlyHeadline,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 4),
            Text(
              r.friendlySubtext,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 15),
            ),
          ] else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'RESULT',
                            style: GoogleFonts.nunito(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: TrustLensColors.textLavender,
                              letterSpacing: 1.1,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: riskColor,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              badgeText,
                              style: GoogleFonts.fredoka(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: r.riskLevel == 'medium'
                                    ? TrustLensColors.inkDark
                                    : Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        r.friendlyHeadline,
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 28),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        r.friendlySubtext,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    MascotAvatar(mood: mood, size: 84, showBorder: true),
                    Positioned(
                      right: -8,
                      top: -10,
                      child: Container(
                        decoration: const BoxDecoration(
                          color: TrustLensColors.cardSurface,
                          shape: BoxShape.circle,
                        ),
                        child: RiskGauge(
                          score: r.threatScore,
                          riskLevel: r.riskLevel,
                          size: 62,
                          compact: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],

          const SizedBox(height: 18),

          // Quoted message ticket (for text) or Image vs ELA viewer (for image)
          if (isImage && (r.originalImageBytes != null || elaBytes != null)) ...[
            _buildImagePreview(r, elaBytes),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: TrustLensColors.cream,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.inputPreview,
                    style: GoogleFonts.nunito(
                      color: TrustLensColors.inkDark,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                  if (r.scamType != null || r.lurePrinciples.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (r.scamType != null)
                          _tagPill('Type: ${r.scamType}', TrustLensColors.danger),
                        for (final lure in r.lurePrinciples)
                          _tagPill(lure, TrustLensColors.inkMuted),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),

          // Conversational Breakdown
          Text(
            widget.mobileHeroStyle ? 'Red flags caught' : 'Conversational Breakdown',
            style: GoogleFonts.fredoka(
              fontSize: 16,
              color: TrustLensColors.textLight,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          if (r.redFlags.isEmpty)
            _breakdownRow(
              Icons.verified_rounded,
              TrustLensColors.safe,
              'No suspicious links, urgency tricks, or tampering cues found.',
            )
          else
            for (final flag in r.redFlags)
              _breakdownRow(Icons.warning_amber_rounded, riskColor, flag),

          if (r.note != null && r.note!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Note: ${r.note}',
              style: GoogleFonts.nunito(
                fontSize: 12,
                color: TrustLensColors.textLavender.withValues(alpha: 0.8),
                fontStyle: FontStyle.italic,
              ),
            ),
          ],

          const SizedBox(height: 16),

          // Warm cream confidence & action callout
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: TrustLensColors.cream,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                Text(
                  r.actionTitle,
                  style: GoogleFonts.fredoka(
                    fontSize: 17,
                    color: TrustLensColors.inkDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  r.actionBody,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.nunito(
                    fontSize: 13,
                    color: TrustLensColors.inkMuted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Confidence: ${(r.confidence * 100).toStringAsFixed(1)}%'
                  '${r.thresholdUsed != null ? '  •  Threshold: ${r.thresholdUsed!.toStringAsFixed(2)}' : ''}',
                  style: GoogleFonts.nunito(
                    fontSize: 11.5,
                    color: TrustLensColors.inkMuted,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (!widget.mobileHeroStyle) ...[
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: widget.onScanAnother,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: TrustLensColors.inkDark,
                      side: const BorderSide(color: TrustLensColors.creamBorder, width: 1.5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Scan Another Message'),
                  ),
                ],
              ],
            ),
          ),

          if (widget.mobileHeroStyle) ...[
            const SizedBox(height: 16),
            HoneyButton(
              label: 'Got it, Scan Another',
              icon: Icons.refresh_rounded,
              onPressed: widget.onScanAnother,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildImagePreview(ScanResult r, dynamic elaBytes) {
    final hasBoth = r.originalImageBytes != null && elaBytes != null;
    final bytes = (_showEla && elaBytes != null) ? elaBytes : r.originalImageBytes;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: TrustLensColors.bgBottom.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: TrustLensColors.cardBorder.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          if (hasBoth)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: _toggleChip(
                      'ELA Heatmap',
                      _showEla,
                      () => setState(() => _showEla = true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _toggleChip(
                      'Original Image',
                      !_showEla,
                      () => setState(() => _showEla = false),
                    ),
                  ),
                ],
              ),
            ),
          if (bytes != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
          if (r.imageDimensions != null) ...[
            const SizedBox(height: 6),
            Text(
              '${r.imageDimensions!['width']} × ${r.imageDimensions!['height']} px  •  ${r.inputPreview}',
              style: GoogleFonts.nunito(
                fontSize: 11.5,
                color: TrustLensColors.textLavender,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _toggleChip(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: active ? TrustLensColors.honeyGold : TrustLensColors.cardSurfaceLight,
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: GoogleFonts.nunito(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: active ? TrustLensColors.inkDark : TrustLensColors.textLight,
          ),
        ),
      ),
    );
  }

  Widget _tagPill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: GoogleFonts.nunito(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  Widget _breakdownRow(IconData icon, Color color, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.nunito(
                color: TrustLensColors.textLight.withValues(alpha: 0.92),
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
