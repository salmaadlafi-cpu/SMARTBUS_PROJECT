import '../models/smartbus_models.dart';

class PassengerNotificationService {
  const PassengerNotificationService();

  List<String> disruptionAlerts(List<Bus> buses) {
    return buses
        .where((bus) => bus.delayed)
        .map((bus) =>
            '${bus.number} ${bus.line}: retard detecte, notification push prete.')
        .toList();
  }

  bool shouldNotifyArrival(
      {required int etaMinutes, required int leadMinutes}) {
    return etaMinutes > 0 && etaMinutes <= leadMinutes;
  }
}
