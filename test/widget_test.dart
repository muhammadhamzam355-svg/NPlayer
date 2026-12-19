import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:novaplayer/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('renders the four primary destinations', (tester) async {
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(NovaPlayerApp(preferences: preferences, enableBrowser: false));
    expect(find.text('Browser'), findsOneWidget);
    expect(find.text('Downloads'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('theme preference is persisted', (tester) async {
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(NovaPlayerApp(preferences: preferences, enableBrowser: false));
    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark theme'));
    await tester.pumpAndSettle();
    expect(preferences.getBool('dark_theme'), isFalse);
  });
}
