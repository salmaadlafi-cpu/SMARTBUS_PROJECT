class Bus {
  const Bus({
    required this.id,
    required this.number,
    required this.line,
    required this.lat,
    required this.lng,
    required this.speed,
    required this.status,
    required this.favorite,
    required this.accessible,
  });

  final int id;
  final String number;
  final String line;
  final double lat;
  final double lng;
  final int speed;
  final String status;
  final bool favorite;
  final bool accessible;

  bool get delayed => status == 'delayed';

  factory Bus.fromJson(Map<String, dynamic> json) {
    return Bus(
      id: json['id'] as int,
      number: json['number'] as String? ?? '',
      line: json['line'] as String? ?? '',
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      speed: (json['speed'] as num?)?.round() ?? 0,
      status: json['status'] as String? ?? 'on_time',
      favorite: json['favorite'] as bool? ?? false,
      accessible:
          json['accessible'] as bool? ?? (json['id'] as int? ?? 0).isOdd,
    );
  }
}

class BusStop {
  const BusStop({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    required this.line,
    required this.distance,
    required this.accessible,
  });

  final int id;
  final String name;
  final double lat;
  final double lng;
  final String line;
  final int distance;
  final bool accessible;

  factory BusStop.fromJson(Map<String, dynamic> json) {
    return BusStop(
      id: json['id'] as int,
      name: json['name'] as String? ?? '',
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      line: json['line'] as String? ?? '',
      distance: (json['distance'] as num?)?.round() ?? 0,
      accessible:
          json['accessible'] as bool? ?? (json['id'] as int? ?? 0).isEven,
    );
  }
}

class EtaInfo {
  const EtaInfo({
    required this.busId,
    required this.busNumber,
    required this.stopId,
    required this.stopName,
    required this.eta,
    required this.delayed,
    required this.status,
  });

  final int busId;
  final String busNumber;
  final int stopId;
  final String stopName;
  final int eta;
  final bool delayed;
  final String status;

  factory EtaInfo.fromJson(Map<String, dynamic> json) {
    return EtaInfo(
      busId: json['busId'] as int? ?? 0,
      busNumber: json['busNumber'] as String? ?? '',
      stopId: json['stopId'] as int? ?? 0,
      stopName: json['stopName'] as String? ?? '',
      eta: json['eta'] as int? ?? 0,
      delayed: json['delayed'] as bool? ?? false,
      status: json['status'] as String? ?? '',
    );
  }
}

class Prediction {
  const Prediction({
    required this.classicEta,
    required this.aiEta,
    required this.reason,
  });

  final int classicEta;
  final int aiEta;
  final String reason;

  factory Prediction.fromJson(Map<String, dynamic> json) {
    return Prediction(
      classicEta: json['eta_classic'] as int? ?? 0,
      aiEta: json['eta_ai'] as int? ?? 0,
      reason: json['reason'] as String? ?? 'normal traffic',
    );
  }
}

class RoutePlan {
  const RoutePlan({
    required this.start,
    required this.destination,
    required this.bestRoute,
    required this.duration,
    required this.transfers,
    required this.stops,
  });

  final String start;
  final String destination;
  final String bestRoute;
  final int duration;
  final int transfers;
  final List<String> stops;

  factory RoutePlan.fromJson(Map<String, dynamic> json) {
    return RoutePlan(
      start: json['start'] as String? ?? '',
      destination: json['destination'] as String? ?? '',
      bestRoute: json['bestRoute'] as String? ?? '',
      duration: json['duration'] as int? ?? 0,
      transfers: json['transfers'] as int? ?? 0,
      stops: (json['stops'] as List<dynamic>? ?? [])
          .map((item) => item.toString())
          .toList(),
    );
  }
}

class WeatherAlert {
  const WeatherAlert({
    required this.temperature,
    required this.condition,
    required this.risk,
    required this.updatedAt,
  });

  final int temperature;
  final String condition;
  final String risk;
  final DateTime updatedAt;

  bool get isSevere => risk == 'storm' || risk == 'flood';
}

class LineRating {
  const LineRating({
    required this.line,
    required this.punctuality,
    required this.cleanliness,
    required this.safety,
    required this.comments,
  });

  final String line;
  final double punctuality;
  final double cleanliness;
  final double safety;
  final List<String> comments;

  double get average => (punctuality + cleanliness + safety) / 3;
}

class ForumTopic {
  const ForumTopic({
    required this.id,
    required this.category,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.flagged,
  });

  final int id;
  final String category;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool flagged;
}

class IncidentReport {
  const IncidentReport({
    required this.type,
    required this.description,
    required this.lat,
    required this.lng,
    required this.photoPath,
    required this.createdAt,
  });

  final String type;
  final String description;
  final double lat;
  final double lng;
  final String photoPath;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'type': type,
        'description': description,
        'lat': lat,
        'lng': lng,
        'photoPath': photoPath,
        'createdAt': createdAt.toIso8601String(),
      };
}

class SearchSuggestion {
  const SearchSuggestion({required this.type, required this.label});

  final String type;
  final String label;

  factory SearchSuggestion.fromJson(Map<String, dynamic> json) {
    return SearchSuggestion(
      type: json['type'] as String? ?? '',
      label: json['label'] as String? ?? '',
    );
  }
}

class DashboardData {
  const DashboardData({
    required this.favoriteBuses,
    required this.tripHistory,
    required this.alerts,
  });

  final List<Bus> favoriteBuses;
  final List<TripHistory> tripHistory;
  final List<PassengerAlert> alerts;

  factory DashboardData.fromJson(Map<String, dynamic> json) {
    return DashboardData(
      favoriteBuses: (json['favoriteBuses'] as List<dynamic>? ?? [])
          .map((item) => Bus.fromJson(item as Map<String, dynamic>))
          .toList(),
      tripHistory: (json['tripHistory'] as List<dynamic>? ?? [])
          .map((item) => TripHistory.fromJson(item as Map<String, dynamic>))
          .toList(),
      alerts: (json['alerts'] as List<dynamic>? ?? [])
          .map((item) => PassengerAlert.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

class TripHistory {
  const TripHistory({
    required this.id,
    required this.title,
    required this.date,
    required this.duration,
  });

  final int id;
  final String title;
  final String date;
  final int duration;

  factory TripHistory.fromJson(Map<String, dynamic> json) {
    return TripHistory(
      id: json['id'] as int? ?? 0,
      title: json['title'] as String? ?? '',
      date: json['date'] as String? ?? '',
      duration: json['duration'] as int? ?? 0,
    );
  }
}

class PassengerAlert {
  const PassengerAlert(
      {required this.id, required this.text, required this.type});

  final int id;
  final String text;
  final String type;

  factory PassengerAlert.fromJson(Map<String, dynamic> json) {
    return PassengerAlert(
      id: json['id'] as int? ?? 0,
      text: json['text'] as String? ?? '',
      type: json['type'] as String? ?? '',
    );
  }
}

class Report {
  const Report({
    required this.id,
    required this.userId,
    required this.busId,
    required this.line,
    required this.type,
    required this.description,
    required this.photoUrl,
    required this.timestamp,
    required this.confirmVotes,
    required this.denyVotes,
    required this.status,
    required this.reliabilityScore,
    required this.voters,
  });

  final String id;
  final String userId;
  final int busId;
  final String line;
  final String type;
  final String description;
  final String photoUrl;
  final DateTime timestamp;
  final int confirmVotes;
  final int denyVotes;
  final String status;
  final double reliabilityScore;
  final List<String> voters;

  factory Report.fromJson(Map<String, dynamic> json) {
    return Report(
      id: json['id'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      busId: json['busId'] as int? ?? 0,
      line: json['line'] as String? ?? '',
      type: json['type'] as String? ?? 'other',
      description: json['description'] as String? ?? '',
      photoUrl: json['photoUrl'] as String? ?? '',
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
      confirmVotes: json['confirmVotes'] as int? ?? 0,
      denyVotes: json['denyVotes'] as int? ?? 0,
      status: json['status'] as String? ?? 'open',
      reliabilityScore: (json['reliabilityScore'] as num?)?.toDouble() ?? 50,
      voters: (json['voters'] as List<dynamic>? ?? const [])
          .map((item) => item.toString())
          .toList(),
    );
  }
}

class UserScore {
  const UserScore({
    required this.score,
    required this.reportCount,
    required this.confirmedCount,
    required this.badge,
  });

  final int score;
  final int reportCount;
  final int confirmedCount;
  final String? badge;

  factory UserScore.fromJson(Map<String, dynamic> json) {
    return UserScore(
      score: json['score'] as int? ?? 0,
      reportCount: json['reportCount'] as int? ?? 0,
      confirmedCount: json['confirmedCount'] as int? ?? 0,
      badge: json['badge'] as String?,
    );
  }
}

class LineReliability {
  const LineReliability({
    required this.line,
    required this.reliabilityScore,
    required this.confirmedReportsLast24h,
  });

  final String line;
  final double reliabilityScore;
  final int confirmedReportsLast24h;

  factory LineReliability.fromJson(Map<String, dynamic> json) {
    return LineReliability(
      line: json['line'] as String? ?? '',
      reliabilityScore: (json['reliabilityScore'] as num?)?.toDouble() ?? 100,
      confirmedReportsLast24h: json['confirmedReportsLast24h'] as int? ?? 0,
    );
  }
}
