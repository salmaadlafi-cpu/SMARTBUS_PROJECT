import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/smartbus_models.dart';
import '../services/api_service.dart';
import '../services/passenger_preferences_service.dart';
import '../widgets/smartbus_components.dart';

class StopsScreen extends StatefulWidget {
  const StopsScreen({super.key, required this.api, required this.stops});

  final ApiService api;
  final List<BusStop> stops;

  @override
  State<StopsScreen> createState() => _StopsScreenState();
}

class _StopsScreenState extends State<StopsScreen> {
  final _prefs = PassengerPreferencesService();
  final _searchController = TextEditingController();
  Set<int> _favorites = const {};
  String _localQuery = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final favorites = await _prefs.favoriteStops();
    if (!mounted) return;
    setState(() {
      _favorites = favorites;
    });
  }

  Future<void> _toggle(BusStop stop) async {
    await _prefs.toggleFavoriteStop(stop.id);
    await _load();
    try {
      final userId = await _prefs.userId();
      final favorite = _favorites.contains(stop.id);
      await widget.api.syncFavoriteStop(
        userId: userId,
        stopId: stop.id,
        favorite: favorite,
      );
    } catch (_) {}
  }

  Future<void> _showEta(BusStop stop) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final buses = await widget.api.getBuses();
      if (buses.isEmpty) {
        messenger.showSnackBar(const SnackBar(
            content: Text('Aucun bus live disponible pour cet arret.')));
        return;
      }
      final bus = buses.firstWhere((item) => item.line == stop.line,
          orElse: () => buses.first);
      final eta = await widget.api.getEta(busId: bus.id, stopId: stop.id);
      messenger.showSnackBar(
          SnackBar(content: Text('${stop.name}: arrivee dans ${eta.eta} min')));
    } catch (error) {
      messenger
          .showSnackBar(SnackBar(content: Text('ETA indisponible: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final stopsByLine = <String, List<BusStop>>{};
    for (final stop in widget.stops) {
      final query = _localQuery.toLowerCase();
      final matches = query.isEmpty ||
          stop.line.toLowerCase().contains(query) ||
          stop.name.toLowerCase().contains(query);
      if (matches) {
        stopsByLine.putIfAbsent(stop.line, () => []).add(stop);
      }
    }
    final lines = stopsByLine.keys.toList()..sort();
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          sliver: SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.search_rounded,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) {
                        setState(() => _localQuery = value.trim());
                      },
                      decoration: InputDecoration(
                        hintText: l10n.searchStopOrLine,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 16),
                      ),
                    ),
                  ),
                  if (_localQuery.isNotEmpty)
                    IconButton(
                      tooltip: 'Effacer',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _localQuery = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
                ],
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          sliver: lines.isEmpty
              ? const SliverToBoxAdapter(
                  child: Text('Aucune ligne ou arret trouve.'),
                )
              : SliverList.builder(
                  itemCount: lines.length,
                  itemBuilder: (context, index) {
                    final line = lines[index];
                    final stops = stopsByLine[line] ?? const <BusStop>[];
                    return _LineStopsCard(
                      line: line,
                      stops: stops,
                      favorites: _favorites,
                      onFavorite: _toggle,
                      onEta: _showEta,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _LineStopsCard extends StatelessWidget {
  const _LineStopsCard({
    required this.line,
    required this.stops,
    required this.favorites,
    required this.onFavorite,
    required this.onEta,
  });

  final String line;
  final List<BusStop> stops;
  final Set<int> favorites;
  final ValueChanged<BusStop> onFavorite;
  final ValueChanged<BusStop> onEta;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        leading: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(Icons.route_rounded, color: scheme.onPrimaryContainer),
        ),
        title: Text(
          '${AppLocalizations.of(context).line} $line',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        subtitle: Text('${stops.length} ${AppLocalizations.of(context).stops}'),
        shape: const Border(),
        collapsedShape: const Border(),
        children: [
          const SizedBox(height: 4),
          ...stops.asMap().entries.map(
                (entry) => _TimelineStopTile(
                  stop: entry.value,
                  isFirst: entry.key == 0,
                  isLast: entry.key == stops.length - 1,
                  favorite: favorites.contains(entry.value.id),
                  onFavorite: () => onFavorite(entry.value),
                  onEta: () => onEta(entry.value),
                ),
              ),
        ],
      ),
    );
  }
}

class _TimelineStopTile extends StatelessWidget {
  const _TimelineStopTile({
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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    width: 2,
                    color: isFirst ? Colors.transparent : scheme.outlineVariant,
                  ),
                ),
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: scheme.tertiary,
                    shape: BoxShape.circle,
                    border: Border.all(color: scheme.surface, width: 3),
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color: isLast ? Colors.transparent : scheme.outlineVariant,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: StopCard(
                stop: stop,
                favorite: favorite,
                onFavorite: onFavorite,
                onEta: onEta,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
