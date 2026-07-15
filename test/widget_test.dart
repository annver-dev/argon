import 'package:flutter_test/flutter_test.dart';

import 'package:argon_calculation/main.dart';

void main() {
  testWidgets('Purge calculator renders core controls', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const PurgeCalculatorApp());

    expect(find.text('Калькулятор задувки аргона'), findsOneWidget);
    expect(find.text('Вычислить'), findsOneWidget);
    expect(find.text('Сбросить'), findsOneWidget);
  });
}
