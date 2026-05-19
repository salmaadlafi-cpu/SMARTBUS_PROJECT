import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_stripe/flutter_stripe.dart';

import 'core/api_config.dart';
import 'core/app_theme.dart';
import 'l10n/app_localizations.dart';
import 'services/api_service.dart';
import 'services/passenger_preferences_service.dart';
import 'screens/auth_gate.dart';
import 'screens/home_shell.dart';
import 'screens/reports_screen.dart';
import 'screens/stops_screen.dart';
import 'screens/subscription_screen.dart';

final navigatorKey = GlobalKey<NavigatorState>();
const stripePublishableKey = String.fromEnvironment('STRIPE_PUBLISHABLE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp();
  } catch (_) {}
  if (stripePublishableKey.isNotEmpty) {
    try {
      Stripe.publishableKey = stripePublishableKey;
      await Stripe.instance.applySettings();
    } catch (error) {
      debugPrint('Stripe init failed: $error');
    }
  }
  final savedLanguage = await PassengerPreferencesService().languageCode();
  runApp(
      SmartBusApp(initialLocale: Locale(savedLanguage == 'ar' ? 'ar' : 'fr')));
}

class SmartBusApp extends StatefulWidget {
  const SmartBusApp({super.key, required this.initialLocale});

  final Locale initialLocale;

  @override
  State<SmartBusApp> createState() => _SmartBusAppState();
}

class _SmartBusAppState extends State<SmartBusApp> {
  ThemeMode _themeMode = ThemeMode.system;
  late Locale _locale;

  @override
  void initState() {
    super.initState();
    _locale = widget.initialLocale;
  }

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    });
  }

  void _changeLocale(Locale locale) {
    setState(() => _locale = locale);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'SmartBus',
      debugShowCheckedModeBanner: false,
      locale: _locale,
      supportedLocales: const [
        Locale('fr'),
        Locale('ar'),
      ],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _themeMode,
      home: AuthGate(
        onToggleTheme: _toggleTheme,
        themeMode: _themeMode,
        locale: _locale,
        onLocaleChanged: _changeLocale,
      ),
      routes: {
        '/dashboard': (_) => HomeShell(
              onToggleTheme: _toggleTheme,
              themeMode: _themeMode,
              locale: _locale,
              onLocaleChanged: _changeLocale,
            ),
        '/stops': (_) => StopsScreen(
              api: ApiService(ApiConfig.defaultBaseUrl),
              stops: const [],
            ),
        '/subscription': (_) =>
            SubscriptionScreen(api: ApiService(ApiConfig.defaultBaseUrl)),
        '/reports': (_) =>
            ReportsScreen(api: ApiService(ApiConfig.defaultBaseUrl)),
      },
    );
  }
}
