
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_kue/app.dart';

void main() {
  testWidgets('POS Kue app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const PosKueApp());

    expect(find.text('POS Kue'), findsOneWidget);
  });
}
