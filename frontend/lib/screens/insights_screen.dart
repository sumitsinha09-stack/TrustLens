import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../models/scan_models.dart';
import '../services/api_service.dart';
import '../theme/trustlens_theme.dart';
import '../widgets/mascot_avatar.dart';

class InsightsScreen extends StatefulWidget {
  final TrustLensApiService api;
  final int refreshToken;

  const InsightsScreen({
    super.key,
    required this.api,
    required this.refreshToken,
  });

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  StatsData? _stats;
  Map<String, dynamic>? _models;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant InsightsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.api.getStats(),
        widget.api.getModelsInfo(),
      ]);
      if (!mounted) return;
      setState(() {
        _stats = results[0] as StatsData;
        _models = results[1] as Map<String, dynamic>;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: TrustLensColors.honeyGold),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const MascotAvatar(mood: MascotMood.alert, size: 108),
              const SizedBox(height: 12),
              Text(
                'Could not reach FastAPI server',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 14),
              ElevatedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final s = _stats!;
    final textMetrics =
        (_models?['metrics']?['text']?['models'] as Map<String, dynamic>?) ?? {};
    final imageMetrics =
        (_models?['metrics']?['image'] as Map<String, dynamic>?) ?? {};

    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1060),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Insights & Models', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text(
                'Live scan stats and trained model performance across modalities.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  _kpiCard('Total Scans', '${s.totalScans}', Icons.radar_rounded, TrustLensColors.honeyGold),
                  _kpiCard('High-Risk Caught', '${s.highRiskScans}', Icons.shield_rounded, TrustLensColors.danger),
                  _kpiCard('Avg Risk Score', '${(s.averageThreatScore * 100).round()}%', Icons.speed_rounded, TrustLensColors.warning),
                  _kpiCard('Active Engines', '3 / 5', Icons.memory_rounded, TrustLensColors.safe),
                ],
              ),
              const SizedBox(height: 26),
              Text('AI Detection Engines', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  _modelCard(
                    'SMS / Smishing',
                    'Live • Calibrated LinearSVC',
                    TrustLensColors.safe,
                    _pct(textMetrics['sms']?['accuracy']),
                    'Threat F1: ${_num(textMetrics['sms']?['binary_safe_vs_threat']?['f1_threat'])}',
                  ),
                  _modelCard(
                    'Email Phishing',
                    'Live • Phishing vs Spam',
                    TrustLensColors.safe,
                    _pct(textMetrics['email']?['accuracy']),
                    'Macro F1: ${_num(textMetrics['email']?['f1_macro'])}',
                  ),
                  _modelCard(
                    'Scam-Type & Lures',
                    'Live • IMC\'25 (8 categories)',
                    TrustLensColors.safe,
                    _pct(textMetrics['scam_type']?['accuracy']),
                    'Lure Micro-F1: ${_num(textMetrics['lure_principles']?['f1_micro'])}',
                  ),
                  _modelCard(
                    'Image Tampering',
                    'Live • 6ch ResNet18 (CASIA2)',
                    TrustLensColors.safe,
                    _pct(imageMetrics['test_all']?['accuracy']),
                    'JPG-only AUC: ${_num(imageMetrics['test_jpg_only']?['roc_auc'])}',
                  ),
                  _modelCard(
                    'Audio Detection',
                    'Pending Dataset (Phase 5)',
                    TrustLensColors.comingSoon,
                    '—',
                    'Voice-clone & scam call detector',
                  ),
                  _modelCard(
                    'Video Detection',
                    'Pending Dataset (Phase 5)',
                    TrustLensColors.comingSoon,
                    '—',
                    'Deepfake frame + audio fusion',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _pct(dynamic v) => v is num ? '${(v * 100).toStringAsFixed(1)}%' : '—';
  String _num(dynamic v) => v is num ? v.toStringAsFixed(3) : '—';

  Widget _kpiCard(String label, String value, IconData icon, Color color) {
    return Container(
      width: 225,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: TrustLensColors.cardSurface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: TrustLensColors.cardBorder.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: color.withValues(alpha: 0.16),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: GoogleFonts.fredoka(
                  fontSize: 22,
                  color: TrustLensColors.textLight,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                label,
                style: GoogleFonts.nunito(
                  fontSize: 12,
                  color: TrustLensColors.textLavender,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _modelCard(
    String title,
    String subtitle,
    Color badgeColor,
    String metric,
    String detail,
  ) {
    return Container(
      width: 315,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: TrustLensColors.cardSurface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: badgeColor.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.fredoka(
                    fontSize: 17,
                    color: TrustLensColors.textLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  badgeColor == TrustLensColors.safe ? 'LIVE' : 'SOON',
                  style: GoogleFonts.nunito(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: GoogleFonts.nunito(
              fontSize: 12,
              color: TrustLensColors.textLavender,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            metric,
            style: GoogleFonts.fredoka(
              fontSize: 28,
              color: TrustLensColors.honeyGold,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            detail,
            style: GoogleFonts.nunito(
              fontSize: 12.5,
              color: TrustLensColors.textLight.withValues(alpha: 0.85),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
