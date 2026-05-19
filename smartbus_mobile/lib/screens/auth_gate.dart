import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import 'auth_screen.dart';
import 'home_shell.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.onToggleTheme,
    required this.themeMode,
    required this.locale,
    required this.onLocaleChanged,
  });

  final VoidCallback onToggleTheme;
  final ThemeMode themeMode;
  final Locale locale;
  final ValueChanged<Locale> onLocaleChanged;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _auth = AuthService();
  bool _loading = true;
  bool _authenticated = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = await _auth.currentUser();
    if (!mounted) return;
    setState(() {
      _authenticated = user != null;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!_authenticated) {
      return AuthScreen(
        onAuthenticated: () => setState(() => _authenticated = true),
      );
    }
    return HomeShell(
      onToggleTheme: widget.onToggleTheme,
      themeMode: widget.themeMode,
      locale: widget.locale,
      onLocaleChanged: widget.onLocaleChanged,
      onLogout: () => setState(() => _authenticated = false),
    );
  }
}
