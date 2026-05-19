import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_localizations.dart';
import '../models/smartbus_models.dart';
import '../services/api_service.dart';
import '../services/passenger_preferences_service.dart';
import '../widgets/smartbus_components.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.api, required this.stops});

  final ApiService api;
  final List<BusStop> stops;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  final _prefs = PassengerPreferencesService();
  Timer? _debounce;
  List<SearchSuggestion> _suggestions = const [];
  List<String> _history = const [];
  Set<int> _favorites = const {};
  String _query = '';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final favorites = await _prefs.favoriteStops();
    if (!mounted) return;
    setState(() {
      _history = prefs.getStringList('smartbus_search_history') ?? const [];
      _favorites = favorites;
    });
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final text = value.trim();
    setState(() {
      _query = text;
      if (text.isEmpty) {
        _suggestions = const [];
        _loading = false;
      }
    });
    if (text.isEmpty || _hasLocalLineMatch(text)) return;
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _loadBackendSuggestions(text),
    );
  }

  Future<void> _loadBackendSuggestions(String value) async {
    if (value != _query || value.isEmpty) return;
    setState(() => _loading = true);
    try {
      final suggestions = await widget.api.search(value);
      if (!mounted || value != _query) return;
      setState(() {
        _suggestions = suggestions;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Recherche indisponible: $error')),
      );
    }
  }

  Future<void> _submitSearch(String value) async {
    final text = value.trim();
    if (text.isEmpty) return;
    await _save(text);
    if (!_hasLocalLineMatch(text)) {
      await _loadBackendSuggestions(text);
    }
  }

  Future<void> _save(String value) async {
    final text = value.trim();
    if (text.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final next =
        [text, ..._history.where((item) => item != text)].take(6).toList();
    await prefs.setStringList('smartbus_search_history', next);
    if (!mounted) return;
    setState(() => _history = next);
  }

  bool _hasLocalLineMatch(String value) {
    final query = value.toLowerCase();
    return widget.stops.any((stop) => stop.line.toLowerCase().contains(query));
  }

  Map<String, List<BusStop>> _stopsByLine() {
    final groups = <String, List<BusStop>>{};
    final query = _query.toLowerCase();
    for (final stop in widget.stops) {
      final matches = query.isEmpty ||
          stop.line.toLowerCase().contains(query) ||
          stop.name.toLowerCase().contains(query);
      if (matches) {
        groups.putIfAbsent(stop.line, () => []).add(stop);
      }
    }
    return groups;
  }

  Future<void> _toggle(BusStop stop) async {
    await _prefs.toggleFavoriteStop(stop.id);
    final favorites = await _prefs.favoriteStops();
    if (mounted) setState(() => _favorites = favorites);
    try {
      final userId = await _prefs.userId();
      await widget.api.syncFavoriteStop(
        userId: userId,
        stopId: stop.id,
        favorite: favorites.contains(stop.id),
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

  void _selectSearchValue(String value) {
    _controller.text = value;
    _controller.selection = TextSelection.collapsed(offset: value.length);
    _onQueryChanged(value);
    _submitSearch(value);
  }

  @override
  Widget build(BuildContext context) {
    final groups = _stopsByLine();
    final lines = groups.keys.toList()..sort();
    final showCatalogue = _query.isEmpty || lines.isNotEmpty;
    final showSuggestions = _query.isNotEmpty && !_hasLocalLineMatch(_query);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        _SearchBarCard(
          controller: _controller,
          loading: _loading,
          onChanged: _onQueryChanged,
          onSubmitted: _submitSearch,
          onClear: () {
            _debounce?.cancel();
            _controller.clear();
            setState(() {
              _query = '';
              _suggestions = const [];
              _loading = false;
            });
          },
        ),
        const SizedBox(height: 14),
        if (_query.isEmpty) ...[
          _HistorySection(history: _history, onSelected: _selectSearchValue),
          const SizedBox(height: 14),
        ],
        if (showSuggestions) ...[
          _SuggestionsSection(
            suggestions: _suggestions,
            loading: _loading,
            onSelected: (item) => _selectSearchValue(item.label),
          ),
          const SizedBox(height: 14),
        ],
        if (showCatalogue)
          _LinesSection(
            lines: lines,
            groups: groups,
            favorites: _favorites,
            onFavorite: _toggle,
            onEta: _showEta,
          )
        else if (!_loading)
          const _EmptyState(),
      ],
    );
  }
}

class _SearchBarCard extends StatelessWidget {
  const _SearchBarCard({
    required this.controller,
    required this.loading,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final bool loading;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            TextField(
              controller: controller,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Rechercher une ligne, un arret ou un lieu...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  tooltip: 'Effacer',
                  onPressed: onClear,
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ),
            if (loading) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
    );
  }
}

class _HistorySection extends StatelessWidget {
  const _HistorySection({required this.history, required this.onSelected});

  final List<String> history;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Recherches recentes',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (history.isEmpty)
          const Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(label: Text('L2 Centre - ENSA')),
              Chip(label: Text('L1')),
              Chip(label: Text('Cafe Glacier')),
            ],
          )
        else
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
      ],
    );
  }
}

class _SuggestionsSection extends StatelessWidget {
  const _SuggestionsSection({
    required this.suggestions,
    required this.loading,
    required this.onSelected,
  });

  final List<SearchSuggestion> suggestions;
  final bool loading;
  final ValueChanged<SearchSuggestion> onSelected;

  @override
  Widget build(BuildContext context) {
    if (loading && suggestions.isEmpty) {
      return Text('Recherche en cours...',
          style: Theme.of(context).textTheme.bodyMedium);
    }
    if (suggestions.isEmpty) {
      return Text('Aucune suggestion trouvee.',
          style: Theme.of(context).textTheme.bodyMedium);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Suggestions', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ...suggestions.map(
          (item) => Card(
            child: ListTile(
              leading: Icon(
                item.type == 'line'
                    ? Icons.alt_route_rounded
                    : item.type == 'stop'
                        ? Icons.place_outlined
                        : Icons.travel_explore_rounded,
              ),
              title: Text(item.label),
              subtitle: Text(item.type),
              onTap: () => onSelected(item),
            ),
          ),
        ),
      ],
    );
  }
}

class _LinesSection extends StatelessWidget {
  const _LinesSection({
    required this.lines,
    required this.groups,
    required this.favorites,
    required this.onFavorite,
    required this.onEta,
  });

  final List<String> lines;
  final Map<String, List<BusStop>> groups;
  final Set<int> favorites;
  final ValueChanged<BusStop> onFavorite;
  final ValueChanged<BusStop> onEta;

  @override
  Widget build(BuildContext context) {
    if (lines.isEmpty) return const _EmptyState();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Lignes de bus', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ...lines.map(
          (line) => _LineStopsCard(
            line: line,
            stops: groups[line] ?? const <BusStop>[],
            favorites: favorites,
            onFavorite: onFavorite,
            onEta: onEta,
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

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Icon(Icons.search_off_rounded,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('Aucune ligne, arret ou adresse trouvee.'),
            ),
          ],
        ),
      ),
    );
  }
}
