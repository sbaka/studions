// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:studions/pages/login.dart';

void main() {
  testWidgets('LoginPage loads correctly', (WidgetTester tester) async {
    // Build our login page and trigger a frame.
    await tester.pumpWidget(
      const MaterialTestApp(child: LoginPage()),
    );

    // Verify that login page elements are present
    expect(find.text('Bienvenu !'), findsOneWidget);
    expect(find.text("Connectez-vous pour profiter de l'application"), findsOneWidget);
  });
}

/// A simple wrapper widget for testing Material widgets
class MaterialTestApp extends StatelessWidget {
  final Widget child;

  const MaterialTestApp({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: child,
    );
  }
}
