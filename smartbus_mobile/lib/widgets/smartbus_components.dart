import 'package:flutter/material.dart';

import '../models/smartbus_models.dart';

class BusStatusBadge extends StatelessWidget {
  const BusStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final delayed = status == 'delayed';
    final color = delayed ? const Color(0xFFEF4444) : const Color(0xFF10B981);
    final icon = delayed ? Icons.warning_amber_rounded : Icons.check_circle;
    return Semantics(
      label: delayed ? 'Bus en retard' : 'Bus a l heure',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: .22)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 6),
            Text(
              delayed ? 'Retard' : 'A l heure',
              style: TextStyle(color: color, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}

class StopCard extends StatelessWidget {
  const StopCard({
    super.key,
    required this.stop,
    required this.favorite,
    required this.onFavorite,
    required this.onEta,
  });

  final BusStop stop;
  final bool favorite;
  final VoidCallback onFavorite;
  final VoidCallback onEta;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: ListTile(
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(Icons.location_on_rounded,
                color: scheme.onPrimaryContainer),
          ),
          title: Text(
            stop.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('${stop.line} - ${stop.distance} m'),
          ),
          trailing: Wrap(
            spacing: 4,
            children: [
              IconButton.filledTonal(
                onPressed: onFavorite,
                icon: Icon(favorite ? Icons.star_rounded : Icons.star_border),
                tooltip:
                    favorite ? 'Retirer des favoris' : 'Ajouter aux favoris',
              ),
              IconButton.filledTonal(
                  onPressed: onEta,
                  icon: const Icon(Icons.schedule_rounded),
                  tooltip: 'Voir arrivee'),
            ],
          ),
        ),
      ),
    );
  }
}

class SkeletonBox extends StatefulWidget {
  const SkeletonBox({super.key, required this.height});

  final double height;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: .45, end: .85).animate(_controller),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
        child: SizedBox(height: widget.height, width: double.infinity),
      ),
    );
  }
}
