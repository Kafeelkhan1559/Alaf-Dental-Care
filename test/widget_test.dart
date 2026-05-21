import 'package:flutter_test/flutter_test.dart';
import 'package:medflow/main.dart';

void main() {
  testWidgets('starts on login screen', (tester) async {
    await tester.pumpWidget(
      ClinicAssistantApp(initialization: Future<void>.value()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Doctor sign in'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });
}
