import 'package:flutter_test/flutter_test.dart';
import 'package:appnexus/main.dart';

void main() {
  testWidgets('AppNexus smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const AppNexusApp());
    expect(find.text('AppNexus'), findsWidgets);
  });
}
