import 'package:flutter_test/flutter_test.dart';
import 'package:medflow/main.dart';

void main() {
  testWidgets('shows role selection screen', (tester) async {
    await tester.pumpWidget(const MedFlowApp());
    await tester.pumpAndSettle();

    expect(find.text('Choose your role'), findsOneWidget);
    expect(find.text('Doctors'), findsOneWidget);
    expect(find.text('Clinic Admin / Receptionist'), findsOneWidget);
  });
}
