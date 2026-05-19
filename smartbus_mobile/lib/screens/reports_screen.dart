import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/smartbus_models.dart';
import '../services/api_service.dart';
import '../services/passenger_preferences_service.dart';
import '../services/photo_picker_stub.dart'
    if (dart.library.html) '../services/photo_picker_web.dart';
import '../services/report_service.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({
    super.key,
    required this.api,
    this.initialLine = 'L1',
    this.initialBusId = 1,
  });

  final ApiService api;
  final String initialLine;
  final int initialBusId;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _prefs = PassengerPreferencesService();
  late final ReportService _reportService;
  List<Report> _reports = const [];
  LineReliability? _reliability;
  String _userId = 'local-passenger';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reportService = ReportService(widget.api);
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    _userId = await _prefs.userId();
    final results = await Future.wait([
      _reportService.getReportsForLine(widget.initialLine),
      _reportService.getLineReliability(widget.initialLine),
    ]);
    if (!mounted) return;
    setState(() {
      _reports = results[0] as List<Report>;
      _reliability = results[1] as LineReliability;
      _loading = false;
    });
  }

  Future<void> _vote(Report report, String vote) async {
    try {
      final updated = await _reportService.vote(
        reportId: report.id,
        userId: _userId,
        vote: vote,
      );
      setState(() {
        _reports = _reports
            .map((item) => item.id == updated.id ? updated : item)
            .toList();
      });
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Vote indisponible: $error')));
    }
  }

  Future<void> _showReportBottomSheet() async {
    String type = 'crowded';
    String photoUrl = '';
    final descriptionController = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) => Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.of(context).viewInsets.bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Nouveau signalement',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(
                        value: 'crowded', child: Text('Bus bondé')),
                    DropdownMenuItem(value: 'breakdown', child: Text('Panne')),
                    DropdownMenuItem(
                        value: 'delay', child: Text('Retard important')),
                    DropdownMenuItem(
                        value: 'door', child: Text('Problème de porte')),
                    DropdownMenuItem(value: 'other', child: Text('Autre')),
                  ],
                  onChanged: (value) {
                    if (value != null) setSheetState(() => type = value);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descriptionController,
                  maxLength: 120,
                  decoration: const InputDecoration(
                      labelText: 'Description optionnelle'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      final selectedPhoto = await pickPhotoDataUrl();
                      if (selectedPhoto != null && selectedPhoto.isNotEmpty) {
                        setSheetState(() => photoUrl = selectedPhoto);
                      }
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Importation de photo disponible sur web.',
                            ),
                          ),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(
                    photoUrl.isEmpty ? 'Importer une photo' : 'Photo importee',
                  ),
                ),
                if (photoUrl.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      photoUrl,
                      height: 140,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: () async {
                      await _reportService.submitReport(
                        userId: _userId,
                        busId: widget.initialBusId,
                        line: widget.initialLine,
                        type: type,
                        description: descriptionController.text.trim(),
                        photoUrl: photoUrl,
                      );
                      if (context.mounted) Navigator.pop(context);
                      await _load();
                    },
                    icon: const Icon(Icons.send),
                    label: const Text('Envoyer'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    descriptionController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reliability = _reliability;
    return Scaffold(
      appBar: AppBar(title: const Text('Signalements communautaires')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                if (reliability != null)
                  _ReliabilityCard(reliability: reliability),
                const SizedBox(height: 10),
                if (_reports.isEmpty)
                  const Text('Aucun signalement sur cette ligne.')
                else
                  ..._reports.map(
                    (report) => _ReportCard(
                      report: report,
                      currentUserId: _userId,
                      onConfirm: () => _vote(report, 'confirm'),
                      onDeny: () => _vote(report, 'deny'),
                    ),
                  ),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showReportBottomSheet,
        child: const Icon(Icons.add_alert),
      ),
    );
  }
}

class _ReliabilityCard extends StatelessWidget {
  const _ReliabilityCard({required this.reliability});

  final LineReliability reliability;

  @override
  Widget build(BuildContext context) {
    final score = reliability.reliabilityScore.round();
    final color = score >= 70
        ? AppTheme.successGreen
        : score >= 40
            ? Colors.amber.shade700
            : AppTheme.alertRed;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Fiabilité ligne ${reliability.line}',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('$score%',
                style: Theme.of(context)
                    .textTheme
                    .headlineLarge
                    ?.copyWith(color: color, fontWeight: FontWeight.w700)),
            Text(
                "${reliability.confirmedReportsLast24h} signalements confirmés aujourd'hui"),
          ],
        ),
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.report,
    required this.currentUserId,
    required this.onConfirm,
    required this.onDeny,
  });

  final Report report;
  final String currentUserId;
  final VoidCallback onConfirm;
  final VoidCallback onDeny;

  @override
  Widget build(BuildContext context) {
    final voted = report.voters.contains(currentUserId);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(_iconFor(report.type),
                    color: Theme.of(context).colorScheme.onPrimaryContainer),
              ),
              title: Text(report.description.isEmpty
                  ? _labelFor(report.type)
                  : report.description),
              subtitle: Text(_timeAgo(report.timestamp)),
              trailing: _StatusChip(status: report.status),
            ),
            if (report.photoUrl.isNotEmpty) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.network(
                  report.photoUrl,
                  height: 180,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    height: 80,
                    alignment: Alignment.center,
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: const Text('Photo indisponible'),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: voted ? null : onConfirm,
                  icon: const Icon(Icons.thumb_up_outlined),
                  label: Text('Confirmer (${report.confirmVotes})'),
                ),
                OutlinedButton.icon(
                  onPressed: voted ? null : onDeny,
                  icon: const Icon(Icons.thumb_down_outlined),
                  label: Text('Signaler faux (${report.denyVotes})'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  IconData _iconFor(String type) => switch (type) {
        'crowded' => Icons.people,
        'breakdown' => Icons.build,
        'delay' => Icons.schedule,
        'door' => Icons.sensor_door,
        _ => Icons.warning_amber,
      };

  String _labelFor(String type) => switch (type) {
        'crowded' => 'Bus bondé',
        'breakdown' => 'Panne',
        'delay' => 'Retard important',
        'door' => 'Problème de porte',
        _ => 'Autre',
      };

  String _timeAgo(DateTime timestamp) {
    final diff = DateTime.now().difference(timestamp);
    if (diff.inMinutes < 60) return 'il y a ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'il y a ${diff.inHours} h';
    return 'il y a ${diff.inDays} j';
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'confirmed' => AppTheme.successGreen,
      'dismissed' => AppTheme.alertRed,
      _ => Colors.grey,
    };
    final label = switch (status) {
      'confirmed' => 'Confirmé',
      'dismissed' => 'Rejeté',
      _ => 'Ouvert',
    };
    return Chip(
      label: Text(label),
      backgroundColor: color.withValues(alpha: .14),
      labelStyle: TextStyle(color: color, fontWeight: FontWeight.w700),
    );
  }
}
