import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proj/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('renders chat page widgets', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('OpenClaw Chat'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(4));
    expect(find.widgetWithText(FilledButton, '发送'), findsOneWidget);
  });
}
