import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_config.dart';
import '../models/smartbus_models.dart';
import '../services/api_service.dart';
import '../services/live_bus_service.dart';
import '../services/passenger_preferences_service.dart';
import '../widgets/smartbus_components.dart';
import 'chatbot_screen.dart';
import 'dashboard_screen.dart';
import 'profile_screen.dart';
import 'subscription_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.onToggleTheme,
    required this.themeMode,
    required this.locale,
    required this.onLocaleChanged,
    this.onLogout,
  });

  final VoidCallback onToggleTheme;
  final ThemeMode themeMode;
  final Locale locale;
  final ValueChanged<Locale> onLocaleChanged;
  final VoidCallback? onLogout;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  String _baseUrl = ApiConfig.defaultBaseUrl;
  List<Bus> _buses = const [];
  List<BusStop> _stops = const [];
  DashboardData? _dashboard;
  bool _loading = true;
  String? _error;
  StreamSubscription<List<Bus>>? _liveSubscription;
  final _passengerPrefs = PassengerPreferencesService();

  ApiService get _api => ApiService(_baseUrl);

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _liveSubscription?.cancel();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      _baseUrl =
          prefs.getString('smartbus_base_url') ?? ApiConfig.defaultBaseUrl;
      final results = await Future.wait([
        _api.getBuses(),
        _api.getStops(),
        _api.getDashboard(),
      ]);
      await _passengerPrefs.cacheStops(results[1] as List<BusStop>);
      if (!mounted) return;
      setState(() {
        _buses = results[0] as List<Bus>;
        _stops = results[1] as List<BusStop>;
        _dashboard = results[2] as DashboardData;
      });
      _startRealtime();
      _showSimulatedAlerts();
    } catch (error) {
      final cachedStops = await _passengerPrefs.cachedStops();
      if (!mounted) return;
      if (cachedStops.isNotEmpty) {
        setState(() {
          _stops = cachedStops;
          _buses = const [];
          _dashboard = null;
          _error = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content:
                  Text('Mode hors ligne: horaires et arrets mis en cache')),
        );
      } else {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startRealtime() {
    _liveSubscription?.cancel();
    _liveSubscription = LiveBusService(_api).watchBuses().listen(
      (buses) {
        if (mounted) setState(() => _buses = buses);
      },
      onError: (_) {},
    );
  }

  void _showSimulatedAlerts() {
    final nearby = _stops.where((stop) => stop.distance < 250).toList();
    final delayed = _buses.where((bus) => bus.delayed).toList();
    final text = nearby.isNotEmpty
        ? 'Bus proche de ${nearby.first.name}'
        : delayed.isNotEmpty
            ? '${delayed.first.number} est en retard'
            : null;
    if (text == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _changeApiUrl() async {
    final controller = TextEditingController(text: _baseUrl);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('API Node.js'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Base URL'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Save')),
        ],
      ),
    );
    if (value == null || value.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('smartbus_base_url', value);
    _baseUrl = value;
    await _bootstrap();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final title = Text(
      'SmartBus',
      style: TextStyle(
        color: scheme.onSurface,
        fontSize: 22,
        fontWeight: FontWeight.w700,
      ),
    );

    if (_loading) {
      return Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: ListView(
            children: const [
              SkeletonBox(height: 96),
              SizedBox(height: 12),
              SkeletonBox(height: 320),
              SizedBox(height: 12),
              SkeletonBox(height: 120),
            ],
          ),
        ),
      );
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(
          title: title,
          actions: [
            IconButton(
              onPressed: _changeApiUrl,
              icon: const Icon(Icons.settings_ethernet),
              tooltip: 'API',
            ),
            IconButton(
              onPressed: _bootstrap,
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh',
            ),
          ],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton.icon(
                    onPressed: _bootstrap,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry')),
              ],
            ),
          ),
        ),
      );
    }

    final pages = [
      DashboardScreen(
          api: _api, buses: _buses, stops: _stops, dashboard: _dashboard),
      SubscriptionScreen(api: _api),
      ProfileScreen(
        api: _api,
        dashboard: _dashboard,
        locale: widget.locale,
        onLocaleChanged: widget.onLocaleChanged,
        onLogout: widget.onLogout,
      ),
      ChatbotScreen(
        api: _api,
        onOpenProfile: () => setState(() => _index = 2),
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: title,
        actions: [
          IconButton(
              onPressed: widget.onToggleTheme,
              icon: const Icon(Icons.dark_mode_outlined),
              tooltip: 'Theme'),
          IconButton(
              onPressed: _changeApiUrl,
              icon: const Icon(Icons.settings_ethernet),
              tooltip: 'API'),
          IconButton(
              onPressed: _bootstrap,
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh'),
        ],
      ),
      body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250), child: pages[_index]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.map_outlined),
              selectedIcon: Icon(Icons.map),
              label: 'Accueil'),
          NavigationDestination(
              icon: Icon(Icons.card_membership), label: 'Pass'),
          NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profil'),
          NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline),
              selectedIcon: Icon(Icons.chat_bubble),
              label: 'Chat'),
        ],
      ),
    );
  }
}
