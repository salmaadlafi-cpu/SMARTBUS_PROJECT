import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../services/api_service.dart';

class ChatbotScreen extends StatefulWidget {
  const ChatbotScreen({super.key, required this.api, this.onOpenProfile});

  final ApiService api;
  final VoidCallback? onOpenProfile;

  @override
  State<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends State<ChatbotScreen> {
  final _controller = TextEditingController();
  final List<_Message> _messages = [
    const _Message(
        text: 'Ask me about buses, ENSA, delays or stops.', fromUser: false),
  ];
  bool _loading = false;

  bool _isClaimIntent(String text) {
    final normalized = text
        .toLowerCase()
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('à', 'a')
        .replaceAll('ù', 'u')
        .replaceAll('ô', 'o');
    return normalized.contains('perdu') ||
        normalized.contains('vole') ||
        normalized.contains('carte') ||
        normalized.contains('marche pas') ||
        normalized.contains('probleme') ||
        normalized.contains('bureau');
  }

  _Message _claimReply() {
    return const _Message(
      text:
          "Ne vous inquietez pas, vous pouvez bloquer votre carte et faire une reclamation directement dans l'application. Nos bureaux principaux se situent egalement Avenue Hassan II a Beni Mellal. Cliquez ci-dessous pour ouvrir votre espace de reclamations.",
      fromUser: false,
      showSupportButton: true,
    );
  }

  Future<Position> _getCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Service de localisation desactive.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw Exception('Permission de localisation refusee.');
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
      ),
    );
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _messages.add(_Message(text: text, fromUser: true));
      _controller.clear();
      _loading = true;
    });
    if (_isClaimIntent(text)) {
      setState(() {
        _messages.add(_claimReply());
        _loading = false;
      });
      return;
    }
    try {
      double latUser = 32.3373;
      double lngUser = -6.3498;
      try {
        final position = await _getCurrentLocation();
        latUser = position.latitude;
        lngUser = position.longitude;
      } catch (locationError) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Position GPS non disponible, utilisation de Beni Mellal: $locationError',
              ),
            ),
          );
        }
      }

      final reply = await widget.api.askChatbot(
        text,
        latUser: latUser,
        lngUser: lngUser,
      );
      if (!mounted) return;
      setState(() {
        _messages.add(_Message(text: reply, fromUser: false));
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _messages.add(_Message(
          text: 'Chatbot indisponible: $error',
          fromUser: false,
        ));
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            itemCount: _messages.length,
            itemBuilder: (context, index) {
              final message = _messages[index];
              return Align(
                alignment: message.fromUser
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Card(
                  color: message.fromUser
                      ? Theme.of(context).colorScheme.primaryContainer
                      : null,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(message.text),
                        if (message.showSupportButton) ...[
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.orange.shade600,
                              foregroundColor: Colors.white,
                              textStyle:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            onPressed: () {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (!mounted) return;
                                widget.onOpenProfile?.call();
                              });
                            },
                            icon: const Icon(Icons.report_problem_outlined),
                            label:
                                const Text('Aller a mes reclamations (Profil)'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                        hintText: 'Which bus goes to ENSA?'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _loading ? null : _send,
                  icon: _loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Message {
  const _Message({
    required this.text,
    required this.fromUser,
    this.showSupportButton = false,
  });

  final String text;
  final bool fromUser;
  final bool showSupportButton;
}
