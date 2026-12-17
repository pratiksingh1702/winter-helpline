import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:winter_helpline/app.dart';

void main() {
  testWidgets('Onboarding renders Winter Helpline title and primary role cards', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: WinterHelplineApp()));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Winter Helpline'), findsOneWidget);
    expect(find.text('I Need Help'), findsOneWidget);
    expect(find.text('I Want to Help'), findsOneWidget);
  });
}
