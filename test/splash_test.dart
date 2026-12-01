import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partner/screens/splash.dart';

Widget _app() => MaterialApp(home: SplashScreen(next: (_) => const Text('next screen')));

void main() {
  testWidgets('logo animation plays and then opens the app', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(seconds: 1)); // artwork wait limit
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.text('next screen'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap skips the animation', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byType(SplashScreen));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('next screen'), findsOneWidget);
  });
}
