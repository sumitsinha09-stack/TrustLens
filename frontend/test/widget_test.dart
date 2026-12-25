import 'package:flutter_test/flutter_test.dart';
import 'package:trustlens/main.dart';

void main() {
  testWidgets('TrustLens app renders scan screen', (WidgetTester tester) async {
    await tester.pumpWidget(const TrustLensApp());
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('TrustLens'), findsOneWidget);
    expect(find.text('Quick-Sample tags'), findsOneWidget);
    expect(find.text('SMS'), findsOneWidget);
    expect(find.text('Image'), findsOneWidget);
    expect(find.text('Audio'), findsOneWidget);
    expect(find.text('Video'), findsOneWidget);
  });
}
