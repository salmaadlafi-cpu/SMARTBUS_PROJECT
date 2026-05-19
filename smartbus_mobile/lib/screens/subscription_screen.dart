import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_stripe/flutter_stripe.dart' as stripe;

import '../core/app_theme.dart';
import '../services/api_service.dart';
import '../services/passenger_preferences_service.dart';
import '../services/subscription_service.dart';
import '../services/web_redirect_stub.dart'
    if (dart.library.html) '../services/web_redirect_web.dart';

class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key, required this.api});

  final ApiService api;

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  final _prefs = PassengerPreferencesService();
  late final SubscriptionService _service;
  bool _loading = true;
  bool _active = false;
  int _currentPeriodEnd = 0;
  String _userId = 'local-passenger';

  @override
  void initState() {
    super.initState();
    _service = SubscriptionService(widget.api);
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    _userId = await _prefs.userId();
    try {
      await _syncCheckoutReturn();
      final active = await _service.isActive(_userId);
      final currentPeriodEnd = await _service.currentPeriodEnd(_userId);
      if (!mounted) return;
      setState(() {
        _active = active;
        _currentPeriodEnd = currentPeriodEnd;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _syncCheckoutReturn() async {
    if (!kIsWeb) return;
    final uri = Uri.base;
    if (uri.queryParameters['checkout'] != 'success') return;
    final sessionId = uri.queryParameters['session_id'];
    if (sessionId == null || sessionId.isEmpty) return;
    final result = await _service.syncCheckoutResult(sessionId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result['active'] == true
              ? 'Abonnement active avec succes.'
              : 'Paiement recu, activation en cours.',
        ),
      ),
    );
  }

  Future<void> _subscribe() async {
    setState(() => _loading = true);
    try {
      final email = 'passager-$_userId@smartbus.local';
      if (kIsWeb) {
        final checkoutUrl = await _service.createCheckoutSession(
          email,
          _userId,
        );
        if (checkoutUrl.isEmpty) {
          throw Exception('URL Stripe Checkout introuvable');
        }
        redirectToUrl(checkoutUrl);
        return;
      }
      final clientSecret = await _service.createSubscription(
        email,
        _userId,
      );
      await stripe.Stripe.instance.initPaymentSheet(
        paymentSheetParameters: stripe.SetupPaymentSheetParameters(
          paymentIntentClientSecret: clientSecret,
          merchantDisplayName: 'SmartBus',
        ),
      );
      await stripe.Stripe.instance.presentPaymentSheet();
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Abonnement indisponible: ${_errorMessage(error)}')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _cancel() async {
    try {
      await _service.cancel(_userId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Abonnement annule.')),
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Annulation impossible: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        if (_active)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: ListTile(
                leading: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppTheme.successGreen.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.verified_rounded,
                      color: AppTheme.successGreen),
                ),
                title: Text("Pass actif jusqu'au ${_formatDate()}"),
                subtitle: const Text('Acces premium SmartBus actif'),
                trailing: TextButton(
                  onPressed: _cancel,
                  child: const Text('Annuler'),
                ),
              ),
            ),
          )
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Icon(Icons.card_membership_rounded,
                        color:
                            Theme.of(context).colorScheme.onTertiaryContainer),
                  ),
                  const SizedBox(height: 16),
                  Text('Pass SmartBus',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text('9.90€/mois',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _subscribe,
                    icon: const Icon(Icons.lock_open_rounded),
                    label: const Text("S'abonner"),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _formatDate() {
    if (_currentPeriodEnd <= 0) return '-';
    final date = DateTime.fromMillisecondsSinceEpoch(_currentPeriodEnd * 1000);
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  String _errorMessage(Object error) {
    if (error.runtimeType.toString() == 'StripeConfigException') {
      return 'cle publique Stripe manquante. Relance Flutter avec --dart-define=STRIPE_PUBLISHABLE_KEY=pk_test_...';
    }
    return error.toString();
  }
}
