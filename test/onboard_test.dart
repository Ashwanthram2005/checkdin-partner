import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/screens/login.dart';

void main() {
  testWidgets('sign-in page offers List your hotel, pointing to the onboarding site', (t) async {
    await t.pumpWidget(const MaterialApp(home: LoginScreen()));
    await t.pump();
    expect(find.text('List your hotel'), findsOneWidget);
    expect(onboardUrl, 'https://onboard.checkdin.in/');
  });
}
