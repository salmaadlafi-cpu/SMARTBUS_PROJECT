import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/smartbus_models.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/passenger_notification_service.dart';
import '../services/passenger_preferences_service.dart';
import 'reports_screen.dart';
import 'subscription_screen.dart';
import 'user_score_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.api,
    required this.dashboard,
    required this.locale,
    required this.onLocaleChanged,
    this.onLogout,
  });

  final ApiService api;
  final DashboardData? dashboard;
  final Locale locale;
  final ValueChanged<Locale> onLocaleChanged;
  final VoidCallback? onLogout;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _prefs = PassengerPreferencesService();
  final _auth = AuthService();
  final _notifications = const PassengerNotificationService();
  int _lead = 7;
  String? _email;
  String complaintStatus = 'none';
  String complaintResponse = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final lead = await _prefs.alertLeadMinutes();
    final user = await _auth.currentUser();
    if (!mounted) return;
    setState(() {
      _lead = lead;
      _email = user?.email;
    });
  }

  Future<void> _saveLead(double value) async {
    final lead = value.round();
    await _prefs.setAlertLeadMinutes(lead);
    setState(() => _lead = lead);
  }

  Future<void> _saveLanguage(String? value) async {
    if (value == null) return;
    await _prefs.setLanguageCode(value);
    if (value == 'fr' || value == 'ar') {
      widget.onLocaleChanged(Locale(value));
    }
  }

  Future<void> _logout() async {
    await _auth.logout();
    widget.onLogout?.call();
  }

  Future<void> _openComplaintSheet() async {
    final reasonController = TextEditingController();
    final descriptionController = TextEditingController();
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
        return Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 12, 20, bottomInset + 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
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
                      Icon(Icons.report_problem_rounded, color: scheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Nouvelle reclamation',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: reasonController,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Motif',
                      hintText: 'Carte perdue, carte bloquee...',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descriptionController,
                    minLines: 3,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      hintText: 'Expliquez votre probleme en quelques mots.',
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: () => Navigator.pop(context, true),
                    icon: const Icon(Icons.send_rounded),
                    label: const Text('Envoyer la reclamation'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    reasonController.dispose();
    descriptionController.dispose();
    if (submitted != true || !mounted) return;
    setState(() {
      complaintStatus = 'pending';
      complaintResponse = '';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Reclamation envoyee au support.')),
    );
  }

  void _markComplaintResolvedForDemo() {
    setState(() {
      complaintStatus = 'resolved';
      complaintResponse =
          'Votre carte a ete bloquee. Une nouvelle carte vous attend au guichet central avec une piece d identite.';
    });
  }

  void _closeComplaintTicket() {
    setState(() {
      complaintStatus = 'none';
      complaintResponse = '';
    });
  }

  Widget _buildComplaintSection(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (complaintStatus == 'pending') {
      return Card(
        color: Colors.orange.shade50,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.hourglass_top_rounded,
                      color: Colors.orange.shade800),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Reclamation en cours de traitement',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Votre demande a bien ete transmise. Le support SmartBus vous repondra prochainement.',
                style: TextStyle(color: Colors.orange.shade900),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _markComplaintResolvedForDemo,
                  child: const Text('Simuler traitement'),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (complaintStatus == 'resolved') {
      return Card(
        color: Colors.green.shade50,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.check_circle_outline_rounded,
                      color: Colors.green.shade700),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Reclamation traitee !',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                complaintResponse,
                style: TextStyle(color: Colors.green.shade900),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  onPressed: _closeComplaintTicket,
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('Fermer le ticket'),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Card(
      child: ListTile(
        leading: Icon(Icons.credit_card_off_rounded, color: scheme.primary),
        title: const Text('Signaler un probleme avec ma carte'),
        subtitle: const Text('Carte perdue, volee, bloquee ou defectueuse'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _openComplaintSheet,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final alerts = widget.dashboard?.alerts ?? const <PassengerAlert>[];
    final delayed =
        widget.dashboard?.favoriteBuses.where((bus) => bus.delayed).toList() ??
            const <Bus>[];
    final disruptionAlerts = _notifications.disruptionAlerts(delayed);
    final l10n = AppLocalizations.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: Text(_email ?? 'Passager SmartBus'),
            subtitle: const Text('Compte connecte'),
            trailing: TextButton(
              onPressed: _logout,
              child: const Text('Deconnexion'),
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Notifications',
                    style: Theme.of(context).textTheme.titleMedium),
                Slider(
                  value: _lead.toDouble(),
                  min: 2,
                  max: 20,
                  divisions: 18,
                  label: '$_lead min',
                  onChanged: (value) => setState(() => _lead = value.round()),
                  onChangeEnd: _saveLead,
                ),
                Text(
                    'Alerte voyageur configuree a T-$_lead min. Push retard/deviation pret cote API.'),
              ],
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.language_rounded),
            title: Text(l10n.language),
            subtitle: Text(
              widget.locale.languageCode == 'ar' ? l10n.arabic : l10n.french,
            ),
            trailing: SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'fr', label: Text(l10n.french)),
                ButtonSegment(value: 'ar', label: Text(l10n.arabic)),
              ],
              selected: {widget.locale.languageCode},
              onSelectionChanged: (value) => _saveLanguage(value.first),
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Alertes recentes',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (alerts.isEmpty && disruptionAlerts.isEmpty)
                  const Text('Aucune perturbation active.')
                else ...[
                  ...alerts.map((alert) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading:
                            const Icon(Icons.notifications_active_outlined),
                        title: Text(alert.text),
                        subtitle: Text(alert.type),
                      )),
                  ...disruptionAlerts.map((alert) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.warning_amber),
                        title: Text(alert),
                      )),
                ],
              ],
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.card_membership),
            title: const Text('Mon abonnement'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => SubscriptionScreen(api: widget.api),
              ),
            ),
          ),
        ),
        _buildComplaintSection(context),
        Card(
          child: ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: const Text('Signalements communautaires'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ReportsScreen(api: widget.api),
              ),
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.verified_outlined),
            title: const Text('Mon score & badge'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => UserScoreScreen(api: widget.api),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
