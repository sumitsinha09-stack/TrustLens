import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../theme/trustlens_theme.dart';
import '../widgets/confetti_backdrop.dart';
import '../widgets/mascot_avatar.dart';
import 'history_screen.dart';
import 'insights_screen.dart';
import 'scan_screen.dart';
import 'tips_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final TrustLensApiService _api = TrustLensApiService();
  int _tabIndex = 0;
  int _refreshToken = 0;
  bool? _apiOnline;

  static const _tabs = <(String, IconData)>[
    ('Scan', Icons.home_rounded),
    ('My History', Icons.history_rounded),
    ('Insights', Icons.insights_rounded),
    ('How to Spot Scams', Icons.lightbulb_outline_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _pingApi();
  }

  Future<void> _pingApi() async {
    try {
      await _api.checkHealth();
      if (mounted) setState(() => _apiOnline = true);
    } catch (_) {
      if (mounted) setState(() => _apiOnline = false);
    }
  }

  void _openSettings() {
    final ctrl = TextEditingController(text: _api.baseUrl);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: TrustLensColors.cardSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          'Server Settings',
          style: GoogleFonts.fredoka(color: TrustLensColors.textLight),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'FastAPI Backend URL',
              style: GoogleFonts.nunito(
                color: TrustLensColors.textLavender,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: ctrl,
              style: GoogleFonts.nunito(color: TrustLensColors.textLight),
              decoration: InputDecoration(
                hintText: 'http://127.0.0.1:8000',
                filled: true,
                fillColor: TrustLensColors.bgBottom,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tip: On a real phone, use your Mac\'s Wi-Fi IP instead of 127.0.0.1.',
              style: GoogleFonts.nunito(
                fontSize: 12,
                color: TrustLensColors.textLavender.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: TrustLensColors.honeyGold,
              foregroundColor: TrustLensColors.inkDark,
            ),
            onPressed: () {
              _api.baseUrl = ctrl.text.trim().isEmpty
                  ? 'http://127.0.0.1:8000'
                  : ctrl.text.trim();
              Navigator.of(ctx).pop();
              _pingApi();
              setState(() => _refreshToken++);
            },
            child: const Text('Save & Test'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;

        final pages = [
          ScanScreen(
            api: _api,
            isWide: isWide,
            onScanCompleted: () => setState(() => _refreshToken++),
          ),
          HistoryScreen(api: _api, refreshToken: _refreshToken),
          InsightsScreen(api: _api, refreshToken: _refreshToken),
          const TipsScreen(),
        ];

        return Scaffold(
          backgroundColor: TrustLensColors.bgTop,
          body: ConfettiBackdrop(
            child: SafeArea(
              child: Column(
                children: [
                  _buildTopBar(isWide),
                  Expanded(
                    child: IndexedStack(index: _tabIndex, children: pages),
                  ),
                ],
              ),
            ),
          ),
          bottomNavigationBar: isWide ? null : _buildBottomNav(),
        );
      },
    );
  }

  Widget _buildTopBar(bool isWide) {
    final statusColor = _apiOnline == null
        ? TrustLensColors.comingSoon
        : _apiOnline!
            ? TrustLensColors.safe
            : TrustLensColors.danger;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 16, vertical: 12),
      decoration: BoxDecoration(
        color: TrustLensColors.navBar.withValues(alpha: 0.92),
        border: Border(
          bottom: BorderSide(
            color: TrustLensColors.cardBorder.withValues(alpha: 0.25),
          ),
        ),
      ),
      child: Row(
        children: [
          const MascotAvatar(mood: MascotMood.detective, size: 36, showBorder: true),
          const SizedBox(width: 10),
          Text(
            'TrustLens',
            style: GoogleFonts.fredoka(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: TrustLensColors.textLight,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
          ),
          const Spacer(),
          if (isWide)
            Row(
              children: [
                for (var i = 0; i < _tabs.length; i++) ...[
                  _navPill(_tabs[i].$1, i),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          IconButton(
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_rounded, color: TrustLensColors.textLavender),
            tooltip: 'Server Settings',
          ),
        ],
      ),
    );
  }

  Widget _navPill(String label, int index) {
    final active = _tabIndex == index;
    return GestureDetector(
      onTap: () => setState(() => _tabIndex = index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: active ? TrustLensColors.cream : TrustLensColors.cardSurfaceLight,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Text(
          label,
          style: GoogleFonts.nunito(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: active ? TrustLensColors.inkDark : TrustLensColors.textLight,
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNav() {
    return NavigationBar(
      backgroundColor: TrustLensColors.navBar,
      indicatorColor: TrustLensColors.honeyGold.withValues(alpha: 0.25),
      selectedIndex: _tabIndex,
      onDestinationSelected: (i) => setState(() => _tabIndex = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Scan'),
        NavigationDestination(icon: Icon(Icons.history_rounded), label: 'History'),
        NavigationDestination(icon: Icon(Icons.insights_rounded), label: 'Insights'),
        NavigationDestination(icon: Icon(Icons.lightbulb_outline_rounded), label: 'Tips'),
      ],
    );
  }
}
