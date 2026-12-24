import 'package:flutter_test/flutter_test.dart';

import 'package:silog_app/main.dart';

void main() {
  testWidgets('SiLog app loads', (WidgetTester tester) async {
    await tester.pumpWidget(const SiLogApp());
    await tester.pump();

    expect(find.byType(SiLogApp), findsOneWidget);
  });
}