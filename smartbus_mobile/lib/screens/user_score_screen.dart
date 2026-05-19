import 'package:flutter/material.dart';

import '../models/smartbus_models.dart';
import '../services/api_service.dart';
import '../services/passenger_preferences_service.dart';
import '../services/report_service.dart';

class UserScoreScreen extends StatefulWidget {
  const UserScoreScreen({super.key, required this.api});

  final ApiService api;

  @override
  State<UserScoreScreen> createState() => _UserScoreScreenState();
}

class _UserScoreScreenState extends State<UserScoreScreen> {
  final _prefs = PassengerPreferencesService();
  late final ReportService _reportService;
  UserScore? _score;

  @override
  void initState() {
    super.initState();
    _reportService = ReportService(widget.api);
    _load();
  }

  Future<void> _load() async {
    final userId = await _prefs.userId();
    final score = await _reportService.getUserScore(userId);
    if (!mounted) return;
    setState(() => _score = score);
  }

  @override
  Widget build(BuildContext context) {
    final score = _score;
    return Scaffold(
      appBar: AppBar(title: const Text('Mon score communautaire')),
      body: score == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                _ScoreCard(score: score),
                const SizedBox(height: 12),
                _ProgressCard(score: score.score),
                const SizedBox(height: 12),
                const _HowItWorks(),
              ],
            ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.score});

  final UserScore score;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text('${score.score} pts',
                style: Theme.of(context).textTheme.headlineLarge),
            if (score.badge != null) ...[
              const SizedBox(height: 10),
              Chip(
                avatar: const Icon(Icons.verified),
                label: Text(score.badge!),
                backgroundColor: score.badge == 'voyageur fiable'
                    ? const Color(0xFFEEEDFE)
                    : const Color(0xFFE6F1FB),
                labelStyle: TextStyle(
                  color: score.badge == 'voyageur fiable'
                      ? const Color(0xFF3C3489)
                      : const Color(0xFF0C447C),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('${score.reportCount} signalements'),
                const SizedBox(width: 18),
                Text('${score.confirmedCount} confirmés'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.score});

  final int score;

  @override
  Widget build(BuildContext context) {
    final nextThreshold = score < 50 ? 50 : 100;
    final nextBadge = score < 50 ? 'contributeur actif' : 'voyageur fiable';
    final remaining = (nextThreshold - score).clamp(0, nextThreshold);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Prochain badge',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            LinearProgressIndicator(
                value: (score / nextThreshold).clamp(0, 1).toDouble()),
            const SizedBox(height: 8),
            Text('$remaining pts pour $nextBadge'),
          ],
        ),
      ),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(12),
        child: Column(
          children: [
            _InfoRow(
                icon: Icons.add_alert,
                text: 'Soumettre un signalement → +0 pts'),
            _InfoRow(
                icon: Icons.thumb_up,
                text: 'Signalement confirmé par la communauté → +10 pts'),
            _InfoRow(
                icon: Icons.thumb_down,
                text: 'Signalement rejeté par la communauté → -5 pts'),
            _InfoRow(
                icon: Icons.verified,
                text: 'Badge voyageur fiable à partir de 100 pts'),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(text),
    );
  }
}
