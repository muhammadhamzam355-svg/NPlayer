import 'package:flutter_test/flutter_test.dart';
import 'package:novaplayer/main.dart';

void main() {
  testWidgets('renders exactly four main navigation destinations', (tester) async {
    await tester.pumpWidget(const NovaPlayerApp());
    expect(find.text('Browser'), findsOneWidget);
    expect(find.text('Downloads'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });
}
