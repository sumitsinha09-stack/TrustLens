import 'package:material_ui/material_ui.dart';

enum MascotMood { detective, alert, safe }

class MascotAvatar extends StatelessWidget {
  final MascotMood mood;
  final double size;
  final bool showBorder;

  const MascotAvatar({
    super.key,
    required this.mood,
    this.size = 110,
    this.showBorder = false,
  });

  String get _assetPath {
    switch (mood) {
      case MascotMood.detective:
        return 'assets/images/mascot_detective.jpg';
      case MascotMood.alert:
        return 'assets/images/mascot_alert.jpg';
      case MascotMood.safe:
        return 'assets/images/mascot_safe.jpg';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: showBorder
            ? Border.all(
                color: Colors.white.withValues(alpha: 0.16),
                width: 2,
              )
            : null,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0E071D).withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipOval(
        child: Image.asset(
          _assetPath,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Container(
            color: const Color(0xFF3E2A63),
            child: const Icon(Icons.smart_toy_rounded, color: Colors.white),
          ),
        ),
      ),
    );
  }
}
