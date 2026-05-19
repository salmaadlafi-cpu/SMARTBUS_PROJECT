import 'dart:async';

import '../models/smartbus_models.dart';
import 'api_service.dart';

class LiveBusService {
  LiveBusService(this.api, {this.interval = const Duration(seconds: 5)});

  final ApiService api;
  final Duration interval;
  Timer? _timer;

  Stream<List<Bus>> watchBuses() {
    late final StreamController<List<Bus>> controller;

    Future<void> refresh() async {
      try {
        controller.add(await api.getBuses());
      } catch (error, stackTrace) {
        controller.addError(error, stackTrace);
      }
    }

    controller = StreamController<List<Bus>>(
      onListen: () {
        refresh();
        _timer = Timer.periodic(interval, (_) => refresh());
      },
      onCancel: () => _timer?.cancel(),
    );
    return controller.stream;
  }
}
