import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:winter_helpline/app.dart';

void main() {
  testWidgets('Onboarding renders Winter Helpline title', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: WinterHelplineApp()));
    await tester.pumpAndSettle();
    expect(find.text('Winter Helpline'), findsOneWidget);
    expect(find.text('I need help (Guest — no login needed)'), findsOneWidget);
  });
}
