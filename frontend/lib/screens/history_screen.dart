import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/scan_models.dart';
import '../services/api_service.dart';
import '../theme/trustlens_theme.dart';
import '../widgets/mascot_avatar.dart';

class HistoryScreen extends StatefulWidget {
  final TrustLensApiService api;
  final int refreshToken;

  const HistoryScreen({
    super.key,
    required this.api,
    required this.refreshToken,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<HistoryItem> _items = [];
  bool _loading = true;
  String? _error;
  String? _modalityFilter;
  String? _riskFilter;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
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
      final list = await widget.api.getHistory(
        modality: _modalityFilter,
        riskLevel: _riskFilter,
      );
      if (!mounted) return;
      setState(() => _items = list);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _delete(int id) async {
    try {
      await widget.api.deleteHistoryItem(id);
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('MMM d, h:mm a');
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1020),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'My History',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                  IconButton(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh_rounded),
                    tooltip: 'Refresh',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip('All', _modalityFilter == null, () {
                      _modalityFilter = null;
                      _load();
                    }),
                    _filterChip('SMS', _modalityFilter == 'text_sms', () {
                      _modalityFilter = 'text_sms';
                      _load();
                    }),
                    _filterChip('Email', _modalityFilter == 'text_email', () {
                      _modalityFilter = 'text_email';
                      _load();
                    }),
                    _filterChip('Image', _modalityFilter == 'image_tampering', () {
                      _modalityFilter = 'image_tampering';
                      _load();
                    }),
                    const SizedBox(width: 12),
                    _filterChip('High Risk', _riskFilter == 'high', () {
                      _riskFilter = _riskFilter == 'high' ? null : 'high';
                      _load();
                    }, color: TrustLensColors.danger),
                    _filterChip('Medium', _riskFilter == 'medium', () {
                      _riskFilter = _riskFilter == 'medium' ? null : 'medium';
                      _load();
                    }, color: TrustLensColors.warning),
                    _filterChip('Low', _riskFilter == 'low', () {
                      _riskFilter = _riskFilter == 'low' ? null : 'low';
                      _load();
                    }, color: TrustLensColors.safe),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: TrustLensColors.honeyGold,
                        ),
                      )
                    : _error != null
                        ? _buildMessage(MascotMood.alert, 'Backend Offline', _error!)
                        : _items.isEmpty
                            ? _buildMessage(
                                MascotMood.detective,
                                'No scans yet!',
                                'Run a scan on SMS, Email, or Image and it will appear here.',
                              )
                            : ListView.separated(
                                itemCount: _items.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 10),
                                itemBuilder: (_, i) {
                                  final item = _items[i];
                                  final color = TrustLensColors.forRisk(item.riskLevel);
                                  return Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: TrustLensColors.cardSurface.withValues(alpha: 0.9),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: TrustLensColors.cardBorder.withValues(alpha: 0.35),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          backgroundColor: color.withValues(alpha: 0.16),
                                          child: Icon(
                                            _iconFor(item.modality),
                                            color: color,
                                            size: 20,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.inputPreview,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: GoogleFonts.nunito(
                                                  color: TrustLensColors.textLight,
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                '${item.verdict.toUpperCase()}  •  ${(item.threatScore * 100).round()}% risk  •  ${fmt.format(item.createdAt.toLocal())}',
                                                style: GoogleFonts.nunito(
                                                  color: TrustLensColors.textLavender,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          onPressed: () => _delete(item.id),
                                          icon: const Icon(
                                            Icons.delete_outline_rounded,
                                            color: TrustLensColors.textLavender,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconFor(String modality) {
    if (modality.contains('email')) return Icons.email_rounded;
    if (modality.contains('image')) return Icons.image_rounded;
    if (modality.contains('audio')) return Icons.mic_rounded;
    if (modality.contains('video')) return Icons.videocam_rounded;
    return Icons.sms_rounded;
  }

  Widget _filterChip(String label, bool active, VoidCallback onTap, {Color? color}) {
    final activeBg = color ?? TrustLensColors.honeyGold;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: active,
        onSelected: (_) => onTap(),
        selectedColor: activeBg,
        backgroundColor: TrustLensColors.cardSurfaceLight,
        labelStyle: GoogleFonts.nunito(
          fontWeight: FontWeight.w800,
          color: active ? TrustLensColors.inkDark : TrustLensColors.textLight,
        ),
      ),
    );
  }

  Widget _buildMessage(MascotMood mood, String title, String body) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MascotAvatar(mood: mood, size: 108, showBorder: true),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
