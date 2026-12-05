// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:test_flutter/main.dart';

void main() {
  testWidgets('Counter increments smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const MyApp());

    // Verify that our counter starts at 0.
    expect(find.text('0'), findsOneWidget);
    expect(find.text('1'), findsNothing);

    // Tap the '+' icon and trigger a frame.
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();

    // Verify that our counter has incremented.
    expect(find.text('0'), findsNothing);
    expect(find.text('1'), findsOneWidget);
  });
}
//makes sure core pages build without throwing layout or null errors
void testPagesRender() {
  testWidgets('core pages render without crashing', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SearchPage()),
    );
    expect(find.byType(SearchPage), findsOneWidget);
    await tester.pumpWidget(
      const MaterialApp(home: Calendar(currentUserId: 'test_user_a')),
    );
    expect(find.byType(Calendar), findsOneWidget);
  });
}