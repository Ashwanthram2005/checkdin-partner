import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'api.dart';
import 'screens/home.dart';
import 'screens/login.dart';
import 'screens/splash.dart';
import 'theme.dart';
import 'widgets.dart';

final navigator = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false; // fonts are bundled
  final signedIn = await httpApi.restore();
  httpApi.onExpired = () => navigator.currentState?.pushNamedAndRemoveUntil('/login', (_) => false);
  runApp(PartnerApp(signedIn: signedIn));
}

class PartnerApp extends StatelessWidget {
  final bool signedIn;
  const PartnerApp({super.key, required this.signedIn});

  @override
  Widget build(BuildContext context) {
    // Light mode only, like the customer app.
    final base = ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: C.bg,
      canvasColor: C.bg,
      dividerColor: C.line,
      colorScheme: ColorScheme.fromSeed(seedColor: P.lime, primary: C.ink, onPrimary: C.bg, surface: C.bg, onSurface: C.ink),
      splashFactory: InkRipple.splashFactory,
    );
    final text = GoogleFonts.plusJakartaSansTextTheme(base.textTheme).apply(bodyColor: C.ink, displayColor: C.ink);
    const digits = [FontFeature.tabularFigures()];
    return MaterialApp(
      title: 'Checkdin Partner',
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        textTheme: text.copyWith(
          bodyMedium: text.bodyMedium?.copyWith(fontFeatures: digits),
          bodyLarge: text.bodyLarge?.copyWith(fontFeatures: digits),
        ),
        textSelectionTheme: TextSelectionThemeData(cursorColor: C.ink, selectionColor: C.limeSoft, selectionHandleColor: C.ink),
      ),
      navigatorKey: navigator,
      builder: (context, child) => DesktopFrame(child: OfflineGate(child: child ?? const SizedBox())),
      initialRoute: signedIn ? '/home' : '/login',
      onGenerateInitialRoutes: (name) => [
        // The logo animation plays first, then opens home or sign-in.
        MaterialPageRoute<void>(builder: (_) => SplashScreen(next: (_) => name == '/home' ? const HomeShell() : const LoginScreen())),
      ],
      routes: {
        '/login': (_) => const LoginScreen(),
        '/home': (_) => const HomeShell(),
      },
    );
  }
}
