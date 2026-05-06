import 'package:flutter_test/flutter_test.dart';
import 'package:medflow/main.dart';

void main() {
  testWidgets('starts on login screen', (tester) async {
    await tester.pumpWidget(const AlafDentalCareApp());
    await tester.pumpAndSettle();

    expect(find.text('Sign in to your account'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
  });
}
