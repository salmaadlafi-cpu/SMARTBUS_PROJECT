import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/smartbus_models.dart';
import '../services/api_service.dart';
import '../services/local_context_service.dart';
import '../services/passenger_notification_service.dart';
import '../services/passenger_preferences_service.dart';
import '../services/report_service.dart';
import '../services/weather_service.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.api,
    required this.buses,
    required this.stops,
    required this.dashboard,
  });

  final ApiService api;
  final List<Bus> buses;
  final List<BusStop> stops;
  final DashboardData? dashboard;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const _sheetMinSize = 0.15;
  static const _sheetInitialSize = 0.28;
  static const _sheetMaxSize = 0.65;

  final _mapController = MapController();
  final _sheetController = DraggableScrollableController();
  final _startController = TextEditingController(text: 'Ma position actuelle');
  final _searchController = TextEditingController();
  final _prefs = PassengerPreferencesService();
  final _local = const LocalContextService();
  final _notifications = const PassengerNotificationService();
  final _weatherService = const WeatherService();
  WeatherAlert? _weather;
  EtaInfo? _eta;
  LineReliability? _lineReliability;
  bool _isSearching = false;
  String? _selectedLine;
  double? _latUser;
  double? _lngUser;
  String? _routeReply;
  int? _routeStartStopId;
  String _searchQuery = '';
  List<SearchSuggestion> _suggestions = const [];
  List<String> _history = const [];
  bool _searchLoading = false;
  bool _locationRequestInFlight = false;
  int _alertLead = 7;
  Set<int> _favorites = const {};
  Map<int, int> _activeStopAlerts = const {};
  Timer? _timer;
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _loadLineReliability();
    _loadWeather();
    _loadSearchHistory();
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldLine =
        oldWidget.buses.isNotEmpty ? oldWidget.buses.first.line : '';
    final newLine = widget.buses.isNotEmpty ? widget.buses.first.line : '';
    if (oldLine != newLine) _loadLineReliability();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchDebounce?.cancel();
    _sheetController.dispose();
    _startController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    final results = await Future.wait([
      _prefs.favoriteStops(),
      _prefs.alertLeadMinutes(),
    ]);
    if (!mounted) return;
    setState(() {
      _favorites = results[0] as Set<int>;
      _alertLead = results[1] as int;
    });
  }

  Future<void> _loadLineReliability() async {
    if (widget.buses.isEmpty) return;
    try {
      final reliability = await ReportService(widget.api)
          .getLineReliability(widget.buses.first.line);
      if (!mounted) return;
      setState(() => _lineReliability = reliability);
    } catch (_) {}
  }

  Future<void> _loadWeather() async {
    try {
      final weather = await _weatherService.currentBeniMellalWeather();
      if (!mounted) return;
      setState(() => _weather = weather);
    } catch (_) {
      if (!mounted) return;
      setState(() => _weather = _local.beniMellalWeather(DateTime.now()));
    }
  }

  Future<void> _loadSearchHistory() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _history =
        prefs.getStringList('smartbus_live_search_history') ??
            const ['L2 Centre - ENSA']);
  }

  Future<void> _saveSearchHistory(String value) async {
    final text = value.trim();
    if (text.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final next =
        [text, ..._history.where((item) => item != text)].take(6).toList();
    await prefs.setStringList('smartbus_live_search_history', next);
    if (mounted) setState(() => _history = next);
  }

  Future<void> _checkAndGetLocation() async {
    if (_locationRequestInFlight) return;
    _locationRequestInFlight = true;
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _setDefaultLocation();
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _setDefaultLocation();
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings:
            const LocationSettings(accuracy: LocationAccuracy.high),
      ).timeout(const Duration(seconds: 8));
      if (!mounted) return;
      _setLocationAfterFrame(position.latitude, position.longitude);
    } catch (_) {
      _setDefaultLocation();
    } finally {
      _locationRequestInFlight = false;
    }
  }

  void _setDefaultLocation() {
    _setLocationAfterFrame(32.3373, -6.3498);
  }

  void _setLocationAfterFrame(double lat, double lng) {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _latUser = lat;
        _lngUser = lng;
      });
    });
  }

  Future<void> _toggleFavorite(BusStop stop) async {
    await _prefs.toggleFavoriteStop(stop.id);
    await _loadPreferences();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${stop.name} synchronise en favori')),
    );
  }

  Future<void> _selectStop(BusStop stop) async {
    if (widget.buses.isEmpty) return;
    final bus = widget.buses.firstWhere(
      (item) => item.line == stop.line,
      orElse: () => widget.buses.first,
    );
    try {
      final eta = await widget.api.getEta(busId: bus.id, stopId: stop.id);
      if (!mounted) return;
      setState(() => _eta = eta);
      if (_notifications.shouldNotifyArrival(
        etaMinutes: eta.eta,
        leadMinutes: _alertLead,
      )) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${eta.busNumber} arrive dans ${eta.eta} min'),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ETA indisponible: $error')),
      );
    }
  }

  Future<void> _showArrivalAlertSheet(BusStop stop) async {
    var selectedMinutes = _activeStopAlerts[stop.id] ?? 5;
    final result = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return _ArrivalAlertSheet(
              stop: stop,
              selectedMinutes: selectedMinutes,
              onChanged: (value) =>
                  setSheetState(() => selectedMinutes = value),
            );
          },
        );
      },
    );
    if (result == null || !mounted) return;
    await _prefs.setAlertLeadMinutes(result == 0 ? 1 : result);
    if (!mounted) return;
    setState(() {
      _alertLead = result == 0 ? 1 : result;
      _activeStopAlerts = {..._activeStopAlerts, stop.id: result};
    });
    final label = result == 0 ? 'immediatement' : '$result minutes avant';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '🔔 Alerte activee : vous serez notifie $label l arrivee au niveau de ${stop.name}.',
        ),
      ),
    );
  }

  void _setStateAfterFrame(VoidCallback update, {VoidCallback? after}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(update);
      after?.call();
    });
  }

  void _showAlerts() {
    final delayed = widget.buses.where((bus) => bus.delayed).toList();
    final message = delayed.isEmpty
        ? 'Aucune alerte en cours.'
        : '${delayed.length} alerte(s): ${delayed.map((bus) => bus.number).join(', ')} en retard.';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _selectLine(String line) {
    FocusManager.instance.primaryFocus?.unfocus();
    _setStateAfterFrame(() {
      _selectedLine = line;
      _isSearching = false;
      _routeReply = null;
    }, after: () {
      _fitMapToLine(line);
      _openBottomSheet();
    });
  }

  void _clearSelectedLine() {
    _resetToNormalLiveView();
  }

  void _resetToNormalLiveView() {
    FocusManager.instance.primaryFocus?.unfocus();
    _searchDebounce?.cancel();
    _setStateAfterFrame(() {
      _startController.text = 'Ma position actuelle';
      _selectedLine = null;
      _isSearching = false;
      _routeReply = null;
      _routeStartStopId = null;
      _suggestions = const [];
      _searchQuery = '';
      _searchLoading = false;
      _searchController.clear();
    }, after: () {
      final target = LatLng(_latUser ?? 32.3373, _lngUser ?? -6.3498);
      _mapController.move(target, 14);
    });
  }

  void _beginSearch() {
    if (_isSearching) {
      _checkAndGetLocation();
      return;
    }
    _setStateAfterFrame(() {
      _isSearching = true;
      _selectedLine = null;
    }, after: () {
      _checkAndGetLocation();
    });
  }

  Future<void> _findBestRoute() async {
    _setStateAfterFrame(() => _isSearching = true);
    await _submitDestination(_searchController.text);
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    final text = value.trim();
    setState(() {
      _searchQuery = text;
      if (text.isEmpty) {
        _suggestions = const [];
        _searchLoading = false;
      }
    });
    if (text.isEmpty) return;
    _searchDebounce = Timer(
      const Duration(milliseconds: 350),
      () => _loadSuggestions(text),
    );
  }

  Future<void> _loadSuggestions(String query) async {
    if (query != _searchQuery || query.isEmpty) return;
    setState(() => _searchLoading = true);
    try {
      final suggestions = await widget.api.search(query);
      if (!mounted || query != _searchQuery) return;
      setState(() {
        _suggestions = suggestions;
        _searchLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _searchLoading = false);
    }
  }

  Future<void> _submitDestination(String value) async {
    final text = value.trim();
    if (text.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    await _checkAndGetLocation();
    await _saveSearchHistory(text);
    setState(() => _searchLoading = true);
    try {
      final reply = await widget.api.askChatbot(
        text,
        latUser: _latUser ?? 32.3373,
        lngUser: _lngUser ?? -6.3498,
      );
      if (!mounted) return;
      final match = RegExp(r'L\d+', caseSensitive: false).firstMatch(reply);
      final line = match?.group(0)?.toUpperCase() ??
          (widget.stops.isNotEmpty ? widget.stops.first.line : 'L1');
      final nearestStop = _nearestStopForLine(line);
      setState(() {
        _routeReply = reply;
        _selectedLine = line;
        _routeStartStopId = nearestStop?.id;
        _isSearching = false;
        _searchLoading = false;
      });
      _fitMapToRoute(line, nearestStop);
    } catch (error) {
      if (!mounted) return;
      setState(() => _searchLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Recherche indisponible: $error')),
      );
    }
  }

  void _fitMapToLine(String line) {
    final points = [
      ...widget.stops
          .where((stop) => stop.line == line)
          .map((stop) => LatLng(stop.lat, stop.lng)),
      ...widget.buses
          .where((bus) => bus.line == line)
          .map((bus) => LatLng(bus.lat, bus.lng)),
    ];
    _fitMap(points);
  }

  BusStop? _nearestStopForLine(String line) {
    final candidates = widget.stops.where((stop) => stop.line == line).toList();
    if (candidates.isEmpty) return null;
    const distance = Distance();
    final user = LatLng(_latUser ?? 32.3373, _lngUser ?? -6.3498);
    candidates.sort((a, b) {
      final distanceA = distance(user, LatLng(a.lat, a.lng));
      final distanceB = distance(user, LatLng(b.lat, b.lng));
      return distanceA.compareTo(distanceB);
    });
    return candidates.first;
  }

  void _fitMapToRoute(String line, BusStop? nearestStop) {
    final linePoints = widget.stops
        .where((stop) => stop.line == line)
        .map((stop) => LatLng(stop.lat, stop.lng))
        .toList();
    final points = <LatLng>[
      if (_latUser != null && _lngUser != null) LatLng(_latUser!, _lngUser!),
      if (nearestStop != null) LatLng(nearestStop.lat, nearestStop.lng),
      ...linePoints,
    ];
    _fitMap(points);
  }

  // Kept for quickly restoring the previous all-network fit behavior.
  // ignore: unused_element
  void _fitMapToAll() {
    final points = [
      ...widget.stops.map((stop) => LatLng(stop.lat, stop.lng)),
      ...widget.buses.map((bus) => LatLng(bus.lat, bus.lng)),
    ];
    _fitMap(points);
  }

  void _fitMap(List<LatLng> points) {
    if (points.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (points.length == 1) {
        _mapController.move(points.first, 14);
        return;
      }
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.fromLTRB(56, 96, 56, 260),
        ),
      );
    });
  }

  void _toggleBottomSheet() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_sheetController.isAttached) return;
      final currentSize = _sheetController.size;
      final targetSize =
          currentSize > _sheetMinSize + 0.05 ? _sheetMinSize : _sheetMaxSize;
      _sheetController.animateTo(
        targetSize,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _openBottomSheet() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_sheetController.isAttached) return;
      _sheetController.animateTo(
        _sheetMaxSize,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final weather = _weather ?? _local.beniMellalWeather(DateTime.now());
    final delayed = widget.buses.where((bus) => bus.delayed).length;
    final reliabilityScore =
        (_lineReliability?.reliabilityScore ?? 100).round();
    final currentLine = _lineReliability?.line ??
        (widget.buses.isNotEmpty
            ? widget.buses.first.line
            : widget.stops.isNotEmpty
                ? widget.stops.first.line
                : 'L1');
    final activeNetworkKm = _networkLengthKm(widget.stops);

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: _ImmersiveMap(
              controller: _mapController,
              buses: widget.buses,
              stops: widget.stops,
              selectedLine: _selectedLine,
              routeStartStopId: _routeStartStopId,
              latUser: _latUser,
              lngUser: _lngUser,
              onStopSelected: _selectStop,
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: _RouteSearchPanel(
                  startController: _startController,
                  destinationController: _searchController,
                  loading: _searchLoading,
                  active: _isSearching ||
                      _selectedLine != null ||
                      _routeReply != null ||
                      _searchController.text.isNotEmpty,
                  onTap: _beginSearch,
                  onDestinationChanged: _onSearchChanged,
                  onDestinationSubmitted: _submitDestination,
                  onFindRoute: _findBestRoute,
                  onClear: _resetToNormalLiveView,
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 184, 16, 0),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _GlassBadge(
                        icon: Icons.place_rounded,
                        iconColor: const Color(0xFF0F5E9C),
                        text:
                            'Beni Mellal • ${weather.temperature}C ${weather.condition}',
                      ),
                      const SizedBox(width: 8),
                      _GlassBadge(
                        icon: Icons.directions_bus_rounded,
                        iconColor: const Color(0xFF0F5E9C),
                        text: '${widget.buses.length} Bus Live',
                      ),
                      const SizedBox(width: 8),
                      _GlassBadge(
                        icon: Icons.warning_amber_rounded,
                        iconColor: const Color(0xFFEF4444),
                        text: '$delayed Alertes',
                      ),
                      const SizedBox(width: 8),
                      _GlassBadge(
                        icon: Icons.settings_input_antenna_rounded,
                        iconColor: const Color(0xFF0F5E9C),
                        text:
                            'Reseau Actif: ${activeNetworkKm.toStringAsFixed(1)}km, $reliabilityScore% fiable',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: MediaQuery.paddingOf(context).bottom + 112,
            child: Tooltip(
              message: 'Voir les alertes en cours',
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.black,
                  elevation: 5,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
                onPressed: _showAlerts,
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('Alertes'),
              ),
            ),
          ),
          DraggableScrollableSheet(
            controller: _sheetController,
            initialChildSize: _sheetInitialSize,
            minChildSize: _sheetMinSize,
            maxChildSize: _sheetMaxSize,
            builder: (context, scrollController) {
              return _StopsBottomSheet(
                controller: scrollController,
                stops: widget.stops,
                favorites: _favorites,
                activeStopAlerts: _activeStopAlerts,
                line: currentLine,
                reliabilityScore: reliabilityScore,
                selectedEta: _eta,
                isSearching: _isSearching,
                selectedLine: _selectedLine,
                routeReply: _routeReply,
                routeStartStopId: _routeStartStopId,
                latUser: _latUser,
                lngUser: _lngUser,
                history: _history,
                suggestions: _suggestions,
                searchLoading: _searchLoading,
                onToggleSheet: _toggleBottomSheet,
                onLineSelected: _selectLine,
                onBackToLines: _clearSelectedLine,
                onSearchSelected: (value) {
                  _searchController.text = value;
                  _searchController.selection =
                      TextSelection.collapsed(offset: value.length);
                  _submitDestination(value);
                },
                onFavorite: _toggleFavorite,
                onEta: _showArrivalAlertSheet,
              );
            },
          ),
        ],
      ),
    );
  }

  double _networkLengthKm(List<BusStop> stops) {
    if (stops.length < 2) return 0;
    const distance = Distance();
    final byLine = <String, List<BusStop>>{};
    for (final stop in stops) {
      byLine.putIfAbsent(stop.line, () => []).add(stop);
    }

    var meters = 0.0;
    for (final lineStops in byLine.values) {
      for (var index = 0; index < lineStops.length - 1; index++) {
        final current = lineStops[index];
        final next = lineStops[index + 1];
        meters += distance(
          LatLng(current.lat, current.lng),
          LatLng(next.lat, next.lng),
        );
      }
    }
    return meters / 1000;
  }
}

class _ImmersiveMap extends StatelessWidget {
  const _ImmersiveMap({
    required this.controller,
    required this.buses,
    required this.stops,
    required this.selectedLine,
    required this.routeStartStopId,
    required this.latUser,
    required this.lngUser,
    required this.onStopSelected,
  });

  final MapController controller;
  final List<Bus> buses;
  final List<BusStop> stops;
  final String? selectedLine;
  final int? routeStartStopId;
  final double? latUser;
  final double? lngUser;
  final ValueChanged<BusStop> onStopSelected;

  @override
  Widget build(BuildContext context) {
    final visibleStops = selectedLine == null
        ? stops
        : stops.where((stop) => stop.line == selectedLine).toList();
    final visibleBuses = selectedLine == null
        ? buses
        : buses.where((bus) => bus.line == selectedLine).toList();
    final routePoints = visibleStops
        .map((stop) => LatLng(stop.lat, stop.lng))
        .toList(growable: false);

    return FlutterMap(
      mapController: controller,
      options: const MapOptions(
        initialCenter: LatLng(32.3373, -6.3498),
        initialZoom: 13,
        interactionOptions: InteractionOptions(flags: InteractiveFlag.all),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'smartbus_mobile',
          tileDisplay:
              const TileDisplay.fadeIn(duration: Duration(milliseconds: 250)),
        ),
        if (selectedLine != null && routePoints.length >= 2)
          PolylineLayer(
            polylines: [
              Polyline(
                points: routePoints,
                color: const Color(0xFF0F5E9C),
                strokeWidth: 5,
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            ...visibleStops.map(
              (stop) => Marker(
                width: 44,
                height: 44,
                point: LatLng(stop.lat, stop.lng),
                child: IconButton(
                  tooltip: stop.name,
                  onPressed: () => onStopSelected(stop),
                  icon: Icon(
                    stop.id == routeStartStopId
                        ? Icons.near_me_rounded
                        : Icons.location_pin,
                    color: stop.id == routeStartStopId
                        ? const Color(0xFF2563EB)
                        : Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ),
            ...visibleBuses.map(
              (bus) => Marker(
                width: 88,
                height: 70,
                point: LatLng(bus.lat, bus.lng),
                child: _BusMarker(bus: bus),
              ),
            ),
            if (latUser != null && lngUser != null)
              Marker(
                width: 46,
                height: 46,
                point: LatLng(latUser!, lngUser!),
                child: const Icon(
                  Icons.my_location_rounded,
                  color: Color(0xFF2563EB),
                  size: 34,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _GlassBadge extends StatelessWidget {
  const _GlassBadge({
    required this.icon,
    required this.iconColor,
    required this.text,
  });

  final IconData icon;
  final Color iconColor;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: .90),
            borderRadius: BorderRadius.circular(999),
            border:
                Border.all(color: scheme.outlineVariant.withValues(alpha: .7)),
            boxShadow: [
              BoxShadow(
                color: scheme.shadow.withValues(alpha: .10),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: iconColor),
                const SizedBox(width: 7),
                Text(
                  text,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RouteSearchPanel extends StatelessWidget {
  const _RouteSearchPanel({
    required this.startController,
    required this.destinationController,
    required this.loading,
    required this.active,
    required this.onTap,
    required this.onDestinationChanged,
    required this.onDestinationSubmitted,
    required this.onFindRoute,
    required this.onClear,
  });

  final TextEditingController startController;
  final TextEditingController destinationController;
  final bool loading;
  final bool active;
  final VoidCallback onTap;
  final ValueChanged<String> onDestinationChanged;
  final ValueChanged<String> onDestinationSubmitted;
  final VoidCallback onFindRoute;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: .96),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: .14),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (active)
                  IconButton(
                    tooltip: 'Retour',
                    onPressed: onClear,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                Expanded(
                  child: _RouteField(
                    controller: startController,
                    icon: Icons.my_location_rounded,
                    iconColor: scheme.primary,
                    hintText: 'Depart',
                    onTap: onTap,
                    onSubmitted: (_) {},
                  ),
                ),
                if (active)
                  IconButton(
                      tooltip: 'Effacer',
                      onPressed: onClear,
                      icon: const Icon(Icons.close_rounded)),
              ],
            ),
            const SizedBox(height: 8),
            _RouteField(
              controller: destinationController,
              icon: Icons.place_outlined,
              iconColor: scheme.primary,
              hintText: 'Destination: ENSA Beni Mellal...',
              onTap: onTap,
              onChanged: onDestinationChanged,
              onSubmitted: onDestinationSubmitted,
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: loading ? null : onFindRoute,
                icon: loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.alt_route_rounded),
                label: const Text('Trouver le meilleur itineraire'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RouteField extends StatelessWidget {
  const _RouteField({
    required this.controller,
    required this.icon,
    required this.iconColor,
    required this.hintText,
    required this.onTap,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final IconData icon;
  final Color iconColor;
  final String hintText;
  final VoidCallback onTap;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextField(
      controller: controller,
      onTap: onTap,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: TextInputAction.search,
      style: TextStyle(color: scheme.onSurface),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
        prefixIcon: Icon(icon, color: iconColor),
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: .55),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.primary),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
  }
}

class _StopsBottomSheet extends StatelessWidget {
  const _StopsBottomSheet({
    required this.controller,
    required this.stops,
    required this.favorites,
    required this.activeStopAlerts,
    required this.line,
    required this.reliabilityScore,
    required this.selectedEta,
    required this.isSearching,
    required this.selectedLine,
    required this.routeReply,
    required this.routeStartStopId,
    required this.latUser,
    required this.lngUser,
    required this.history,
    required this.suggestions,
    required this.searchLoading,
    required this.onToggleSheet,
    required this.onLineSelected,
    required this.onBackToLines,
    required this.onSearchSelected,
    required this.onFavorite,
    required this.onEta,
  });

  final ScrollController controller;
  final List<BusStop> stops;
  final Set<int> favorites;
  final Map<int, int> activeStopAlerts;
  final String line;
  final int reliabilityScore;
  final EtaInfo? selectedEta;
  final bool isSearching;
  final String? selectedLine;
  final String? routeReply;
  final int? routeStartStopId;
  final double? latUser;
  final double? lngUser;
  final List<String> history;
  final List<SearchSuggestion> suggestions;
  final bool searchLoading;
  final VoidCallback onToggleSheet;
  final ValueChanged<String> onLineSelected;
  final VoidCallback onBackToLines;
  final ValueChanged<String> onSearchSelected;
  final ValueChanged<BusStop> onFavorite;
  final ValueChanged<BusStop> onEta;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final allStops = stops.isEmpty
        ? const [
            BusStop(
              id: 1,
              name: 'Arret 01',
              lat: 32.316087,
              lng: -6.382085,
              line: 'L1',
              distance: 180,
              accessible: true,
            ),
            BusStop(
              id: 2,
              name: 'Arret 02',
              lat: 32.326368,
              lng: -6.378544,
              line: 'L1',
              distance: 210,
              accessible: true,
            ),
            BusStop(
              id: 7,
              name: 'Arret 07',
              lat: 32.337082,
              lng: -6.352516,
              line: 'L1',
              distance: 240,
              accessible: true,
            ),
            BusStop(
              id: 6,
              name: 'Arret 06',
              lat: 32.334099,
              lng: -6.358422,
              line: 'L1',
              distance: 220,
              accessible: true,
            ),
          ]
        : stops;
    final lineStops = selectedLine == null
        ? allStops
        : allStops.where((stop) => stop.line == selectedLine).toList();
    final visibleStops = routeReply == null
        ? lineStops
        : _nearestRouteStop(lineStops, routeStartStopId, latUser, lngUser);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: .18),
            blurRadius: 28,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: ListView.builder(
        controller: controller,
        padding:
            const EdgeInsets.only(top: 20, left: 16, right: 16, bottom: 40),
        itemCount: 2,
        itemBuilder: (context, index) {
          if (index == 0) return _SheetHandle(onTap: onToggleSheet);
          if (isSearching) {
            return _SearchPanelContent(
              history: history,
              suggestions: suggestions,
              loading: searchLoading,
              onSelected: onSearchSelected,
            );
          }
          if (selectedLine == null) {
            return _LineCatalog(
              stops: allStops,
              onLineSelected: onLineSelected,
            );
          }
          return _PanelTimelineContent(
            stops: visibleStops.take(12).toList(),
            favorites: favorites,
            activeStopAlerts: activeStopAlerts,
            line: selectedLine ?? line,
            reliabilityScore: reliabilityScore,
            eta: selectedEta,
            routeReply: routeReply,
            latUser: latUser,
            lngUser: lngUser,
            showBack: true,
            onBack: onBackToLines,
            onFavorite: onFavorite,
            onEta: onEta,
          );
        },
      ),
    );
  }

  List<BusStop> _nearestRouteStop(
    List<BusStop> stops,
    int? preferredStopId,
    double? latUser,
    double? lngUser,
  ) {
    if (stops.isEmpty) return const [];
    final preferred = stops.where((stop) => stop.id == preferredStopId);
    if (preferred.isNotEmpty) return [preferred.first];
    if (latUser == null || lngUser == null) return [stops.first];
    const distance = Distance();
    final user = LatLng(latUser, lngUser);
    final sorted = [...stops]..sort((a, b) {
        final distanceA = distance(user, LatLng(a.lat, a.lng));
        final distanceB = distance(user, LatLng(b.lat, b.lng));
        return distanceA.compareTo(distanceB);
      });
    return [sorted.first];
  }
}

class _PanelTimelineContent extends StatelessWidget {
  const _PanelTimelineContent({
    required this.stops,
    required this.favorites,
    required this.activeStopAlerts,
    required this.line,
    required this.reliabilityScore,
    required this.eta,
    required this.routeReply,
    required this.latUser,
    required this.lngUser,
    required this.showBack,
    required this.onBack,
    required this.onFavorite,
    required this.onEta,
  });

  final List<BusStop> stops;
  final Set<int> favorites;
  final Map<int, int> activeStopAlerts;
  final String line;
  final int reliabilityScore;
  final EtaInfo? eta;
  final String? routeReply;
  final double? latUser;
  final double? lngUser;
  final bool showBack;
  final VoidCallback onBack;
  final ValueChanged<BusStop> onFavorite;
  final ValueChanged<BusStop> onEta;

  @override
  Widget build(BuildContext context) {
    final midpoint = (stops.length / 2).ceil();
    final leftStops = stops.take(midpoint).toList();
    final rightStops = stops.skip(midpoint).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showBack)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back_rounded),
              label: const Text('Retour'),
            ),
          ),
        _PanelHeader(line: line, reliabilityScore: reliabilityScore, eta: eta),
        if (showBack) ...[
          const SizedBox(height: 8),
          _SelectedLineStopsBar(line: line, stops: stops),
        ],
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns = constraints.maxWidth >= 720;
            if (!twoColumns) {
              return _TimelineColumn(
                stops: stops,
                favorites: favorites,
                activeStopAlerts: activeStopAlerts,
                routeReply: routeReply,
                latUser: latUser,
                lngUser: lngUser,
                onFavorite: onFavorite,
                onEta: onEta,
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _TimelineColumn(
                    stops: leftStops,
                    favorites: favorites,
                    activeStopAlerts: activeStopAlerts,
                    routeReply: routeReply,
                    latUser: latUser,
                    lngUser: lngUser,
                    onFavorite: onFavorite,
                    onEta: onEta,
                  ),
                ),
                const SizedBox(width: 38),
                Expanded(
                  child: _TimelineColumn(
                    stops: rightStops,
                    favorites: favorites,
                    activeStopAlerts: activeStopAlerts,
                    routeReply: routeReply,
                    latUser: latUser,
                    lngUser: lngUser,
                    onFavorite: onFavorite,
                    onEta: onEta,
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _LineCatalog extends StatelessWidget {
  const _LineCatalog({required this.stops, required this.onLineSelected});

  final List<BusStop> stops;
  final ValueChanged<String> onLineSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final grouped = <String, List<BusStop>>{};
    for (final stop in stops) {
      grouped.putIfAbsent(stop.line, () => []).add(stop);
    }
    final lines = grouped.keys.toList()..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Choisir une ligne',
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Selectionnez une ligne pour afficher son parcours sur la carte.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 720 ? 3 : 2;
            const spacing = 10.0;
            final width =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: lines.map((line) {
                final count = grouped[line]?.length ?? 0;
                return SizedBox(
                  width: width,
                  child: _LineCatalogCard(
                    line: line,
                    stopCount: count,
                    onTap: () => onLineSelected(line),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}

class _LineCatalogCard extends StatelessWidget {
  const _LineCatalogCard({
    required this.line,
    required this.stopCount,
    required this.onTap,
  });

  final String line;
  final int stopCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: .55),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      Icons.route_rounded,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const Spacer(),
                  Icon(Icons.chevron_right_rounded,
                      color: scheme.onSurfaceVariant),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Ligne $line',
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$stopCount arrets',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectedLineStopsBar extends StatelessWidget {
  const _SelectedLineStopsBar({required this.line, required this.stops});

  final String line;
  final List<BusStop> stops;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _LinePill(line: line),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${stops.length} arrets disponibles dans cette ligne',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: stops
                  .map(
                    (stop) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Chip(
                        avatar: const Icon(Icons.place_outlined, size: 16),
                        label: Text(stop.name),
                        backgroundColor: scheme.surface,
                        side: BorderSide(color: scheme.outlineVariant),
                        labelStyle: TextStyle(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchPanelContent extends StatelessWidget {
  const _SearchPanelContent({
    required this.history,
    required this.suggestions,
    required this.loading,
    required this.onSelected,
  });

  final List<String> history;
  final List<SearchSuggestion> suggestions;
  final bool loading;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Recherche trajet',
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Choisissez une recherche recente ou une suggestion.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
        ),
        const SizedBox(height: 16),
        Text('Recherches recentes',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.bold,
                )),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: history
              .map(
                (item) => ActionChip(
                  avatar: const Icon(Icons.history_rounded, size: 18),
                  label: Text(item),
                  onPressed: () => onSelected(item),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Text('Suggestions',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.bold,
                    )),
            if (loading) ...[
              const SizedBox(width: 10),
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        if (suggestions.isEmpty && !loading)
          Text(
            'Tapez une destination dans la barre de recherche.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          )
        else
          ...suggestions.map(
            (item) => ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.place_outlined),
              title: Text(
                item.label,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(item.type),
              onTap: () => onSelected(item.label),
            ),
          ),
      ],
    );
  }
}

class _TimelineColumn extends StatelessWidget {
  const _TimelineColumn({
    required this.stops,
    required this.favorites,
    required this.activeStopAlerts,
    required this.routeReply,
    required this.latUser,
    required this.lngUser,
    required this.onFavorite,
    required this.onEta,
  });

  final List<BusStop> stops;
  final Set<int> favorites;
  final Map<int, int> activeStopAlerts;
  final String? routeReply;
  final double? latUser;
  final double? lngUser;
  final ValueChanged<BusStop> onFavorite;
  final ValueChanged<BusStop> onEta;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: stops.asMap().entries.map((entry) {
        final index = entry.key;
        final stop = entry.value;
        return _CompactTimelineStopRow(
          stop: stop,
          isFirst: index == 0,
          isLast: index == stops.length - 1,
          favorite: favorites.contains(stop.id),
          alertActive: activeStopAlerts.containsKey(stop.id),
          routeReply: routeReply,
          latUser: latUser,
          lngUser: lngUser,
          onFavorite: () => onFavorite(stop),
          onEta: () => onEta(stop),
        );
      }).toList(),
    );
  }
}

class _CompactTimelineStopRow extends StatelessWidget {
  const _CompactTimelineStopRow({
    required this.stop,
    required this.isFirst,
    required this.isLast,
    required this.favorite,
    required this.alertActive,
    required this.routeReply,
    required this.latUser,
    required this.lngUser,
    required this.onFavorite,
    required this.onEta,
  });

  final BusStop stop;
  final bool isFirst;
  final bool isLast;
  final bool favorite;
  final bool alertActive;
  final String? routeReply;
  final double? latUser;
  final double? lngUser;
  final VoidCallback onFavorite;
  final VoidCallback onEta;

  int get walkingMinutes {
    if (latUser != null && lngUser != null) {
      const distance = Distance();
      final meters = distance(
        LatLng(latUser!, lngUser!),
        LatLng(stop.lat, stop.lng),
      );
      return (meters / 80).ceil().clamp(1, 99);
    }
    return (stop.distance / 80).ceil().clamp(1, 99);
  }

  int get walkingMeters {
    if (latUser != null && lngUser != null) {
      const distance = Distance();
      return distance(
        LatLng(latUser!, lngUser!),
        LatLng(stop.lat, stop.lng),
      ).round();
    }
    return stop.distance;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final timelineColor = scheme.primary.withValues(alpha: .75);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 30,
            height: 78,
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    width: 3,
                    color: isFirst ? Colors.transparent : timelineColor,
                  ),
                ),
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: timelineColor, width: 3),
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 3,
                    color: isLast ? Colors.transparent : timelineColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          routeReply == null
                              ? stop.name
                              : '${stop.name} - Le plus proche de vous',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _LinePill(line: stop.line),
                      const SizedBox(width: 10),
                      _WalkTimePill(
                        minutes: walkingMinutes,
                        meters: routeReply == null ? null : walkingMeters,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: favorite ? 'Retirer des favoris' : 'Ajouter aux favoris',
            onPressed: onFavorite,
            icon: Icon(
              favorite ? Icons.star_rounded : Icons.star_border_rounded,
              color: favorite ? const Color(0xFFF59E0B) : scheme.onSurface,
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Alerte arrivee',
            onPressed: onEta,
            icon: Icon(
              alertActive
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_none_rounded,
              color: alertActive ? const Color(0xFFF59E0B) : scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Tooltip(
        message: 'Cliquer pour ouvrir ou fermer le panneau',
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 2, 28, 16),
            child: Container(
              width: 52,
              height: 6,
              decoration: BoxDecoration(
                color: scheme.outline,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PanelHeader extends StatelessWidget {
  const _PanelHeader({
    required this.line,
    required this.reliabilityScore,
    required this.eta,
  });

  final String line;
  final int reliabilityScore;
  final EtaInfo? eta;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Arrets proches',
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          _ReliabilityChip(line: line, score: reliabilityScore),
          if (eta != null) ...[
            const SizedBox(width: 8),
            Text(
              '${eta!.eta} min',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w900,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReliabilityChip extends StatelessWidget {
  const _ReliabilityChip({required this.line, required this.score});

  final String line;
  final int score;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const good = Color(0xFF22C55E);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: good.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: good.withValues(alpha: .28)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                color: good,
                shape: BoxShape.circle,
              ),
              child: SizedBox(width: 8, height: 8),
            ),
            const SizedBox(width: 6),
            Text(
              'Fiabilite ligne $line : $score%',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.brightness == Brightness.dark
                        ? const Color(0xFFBBF7D0)
                        : Colors.green.shade900,
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DirectionHintCard extends StatelessWidget {
  const _DirectionHintCard({required this.stop, required this.walkingMinutes});

  final BusStop stop;
  final int walkingMinutes;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text =
        'Pour aller vers votre destination, marchez environ $walkingMinutes min jusqu a ${stop.name}, puis prenez la ligne ${stop.line}. Suivez les indications du chatbot pour descendre a l arret recommande.';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.assistant_direction_rounded,
              size: 17,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

// Kept for switching the panel back from debug rows to real stops.
// ignore: unused_element
class _TimelineStopRow extends StatelessWidget {
  const _TimelineStopRow({
    required this.stop,
    required this.isFirst,
    required this.isLast,
    required this.favorite,
    required this.onFavorite,
    required this.onEta,
  });

  final BusStop stop;
  final bool isFirst;
  final bool isLast;
  final bool favorite;
  final VoidCallback onFavorite;
  final VoidCallback onEta;

  int get walkingMinutes => (stop.distance / 80).ceil().clamp(1, 99);

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onEta,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 30,
              child: Column(
                children: [
                  Expanded(
                    child: Container(
                      width: 2,
                      color: isFirst
                          ? Colors.transparent
                          : const Color(0xFFD8E7F5),
                    ),
                  ),
                  Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F5E9C),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x220F5E9C),
                          blurRadius: 8,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Container(
                      width: 2,
                      color:
                          isLast ? Colors.transparent : const Color(0xFFD8E7F5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 7,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          stop.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF172033),
                                  ),
                        ),
                        _LinePill(line: stop.line),
                        _WalkTimePill(minutes: walkingMinutes),
                      ],
                    ),
                    _DirectionHintCard(
                      stop: stop,
                      walkingMinutes: walkingMinutes,
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: favorite
                        ? 'Retirer des favoris'
                        : 'Ajouter aux favoris',
                    onPressed: onFavorite,
                    icon: Icon(
                      favorite ? Icons.star_rounded : Icons.star_border_rounded,
                      color: favorite
                          ? const Color(0xFFF59E0B)
                          : const Color(0xFF667085),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Alerte arrivee',
                    onPressed: onEta,
                    icon: const Icon(
                      Icons.notifications_none_rounded,
                      color: Color(0xFF0F5E9C),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WalkTimePill extends StatelessWidget {
  const _WalkTimePill({required this.minutes, this.meters});

  final int minutes;
  final int? meters;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.directions_walk_rounded,
          size: 16,
          color: scheme.onSurfaceVariant,
        ),
        const SizedBox(width: 4),
        Text(
          meters == null ? '$minutes min' : '$minutes min - ${meters}m',
          style: Theme.of(context)
              .textTheme
              .labelLarge
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _ArrivalAlertSheet extends StatelessWidget {
  const _ArrivalAlertSheet({
    required this.stop,
    required this.selectedMinutes,
    required this.onChanged,
  });

  final BusStop stop;
  final int selectedMinutes;
  final ValueChanged<int> onChanged;

  static const _options = [
    _AlertTiming(0, 'Immediat', Icons.directions_walk_rounded),
    _AlertTiming(2, '2 min avant', Icons.timer_outlined),
    _AlertTiming(5, '5 min avant', Icons.timer_outlined),
    _AlertTiming(10, '10 min avant', Icons.timer_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 10, 20, bottom + 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 46,
                  height: 5,
                  decoration: BoxDecoration(
                    color: scheme.outline,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(
                      Icons.notifications_active_rounded,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "M'alerter avant l'arrivee du bus",
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          stop.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: _options.map((option) {
                  final selected = selectedMinutes == option.minutes;
                  return ChoiceChip(
                    selected: selected,
                    avatar: Icon(option.icon, size: 18),
                    label: Text(option.label),
                    onSelected: (_) => onChanged(option.minutes),
                    selectedColor: scheme.tertiaryContainer,
                    backgroundColor: scheme.surfaceContainerHighest,
                    side: BorderSide(
                      color: selected ? scheme.tertiary : scheme.outlineVariant,
                    ),
                    labelStyle: TextStyle(
                      color: selected
                          ? scheme.onTertiaryContainer
                          : scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context, selectedMinutes),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text("Activer l'alerte intelligente"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlertTiming {
  const _AlertTiming(this.minutes, this.label, this.icon);

  final int minutes;
  final String label;
  final IconData icon;
}

class _LinePill extends StatelessWidget {
  const _LinePill({required this.line});

  final String line;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Text(
          line,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: scheme.onPrimaryContainer,
                fontWeight: FontWeight.w800,
              ),
        ),
      ),
    );
  }
}

class _BusMarker extends StatelessWidget {
  const _BusMarker({required this.bus});

  final Bus bus;

  Color get color {
    if (bus.status == 'stopped') return const Color(0xFF6B7280);
    if (bus.delayed) return const Color(0xFFEF4444);
    return const Color(0xFF10B981);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: '${bus.number} ${bus.line}',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.surface, width: 2),
              boxShadow: [
                BoxShadow(
                  color: scheme.shadow.withValues(alpha: .22),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const SizedBox(
              width: 42,
              height: 38,
              child: Icon(Icons.directions_bus_rounded, color: Colors.white),
            ),
          ),
          const SizedBox(height: 3),
          DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              child: Text(
                bus.number,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w900,
                    ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
