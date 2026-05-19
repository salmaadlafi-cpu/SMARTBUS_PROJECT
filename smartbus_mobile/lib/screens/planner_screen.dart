import 'package:flutter/material.dart';

import '../models/smartbus_models.dart';
import '../services/api_service.dart';

class PlannerScreen extends StatefulWidget {
  const PlannerScreen({super.key, required this.api});

  final ApiService api;

  @override
  State<PlannerScreen> createState() => _PlannerScreenState();
}

class _PlannerScreenState extends State<PlannerScreen> {
  final _start = TextEditingController(text: 'Centre Ville');
  final _destination = TextEditingController(text: 'ENSA Beni Mellal');
  RoutePlan? _plan;
  bool _loading = false;

  Future<void> _planRoute() async {
    setState(() => _loading = true);
    final plan = await widget.api.planRoute(_start.text, _destination.text);
    if (!mounted) return;
    setState(() {
      _plan = plan;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        TextField(
          controller: _start,
          decoration: const InputDecoration(
              labelText: 'Start', prefixIcon: Icon(Icons.trip_origin)),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _destination,
          decoration: const InputDecoration(
              labelText: 'Destination', prefixIcon: Icon(Icons.flag_outlined)),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _loading ? null : _planRoute,
          icon: const Icon(Icons.route),
          label: Text(_loading ? 'Planning...' : 'Find best route'),
        ),
        const SizedBox(height: 16),
        if (_plan != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_plan!.bestRoute,
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(
                      '${_plan!.duration} min - ${_plan!.transfers} transfer(s)'),
                  const Divider(height: 24),
                  ..._plan!.stops.map(
                    (stop) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.circle, size: 12),
                      title: Text(stop),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
