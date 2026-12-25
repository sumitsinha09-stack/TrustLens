import 'package:material_ui/material_ui.dart';

import 'screens/app_shell.dart';
import 'theme/trustlens_theme.dart';

void main() {
  runApp(const TrustLensApp());
}

class TrustLensApp extends StatelessWidget {
  const TrustLensApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TrustLens',
      debugShowCheckedModeBanner: false,
      theme: buildTrustLensTheme(),
      home: const AppShell(),
    );
  }
}
