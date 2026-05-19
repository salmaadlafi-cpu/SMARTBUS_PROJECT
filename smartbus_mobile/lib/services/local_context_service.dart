import '../models/smartbus_models.dart';

class LocalContextService {
  const LocalContextService();

  bool isRamadanSchedule(DateTime date) {
    final start = _estimatedRamadanStart(date.year);
    final end = start.add(const Duration(days: 29));
    return !date.isBefore(start) && !date.isAfter(end);
  }

  DateTime _estimatedRamadanStart(int year) {
    final known2026Start = DateTime(2026, 2, 18);
    final deltaYears = year - 2026;
    return known2026Start.subtract(Duration(days: 11 * -deltaYears));
  }

  WeatherAlert beniMellalWeather(DateTime now) {
    final hotHours = now.hour >= 12 && now.hour <= 17;
    final rainySeason = now.month >= 10 || now.month <= 4;
    final stormRisk = rainySeason && (now.day % 5 == 0 || now.hour >= 18);
    return WeatherAlert(
      temperature: hotHours ? 31 : 24,
      condition: stormRisk ? 'Orages possibles' : 'Ciel clair',
      risk: stormRisk ? 'storm' : 'normal',
      updatedAt: now,
    );
  }

  List<LineRating> ratings() => const [
        LineRating(
          line: 'L1',
          punctuality: 4.2,
          cleanliness: 3.8,
          safety: 4.4,
          comments: [
            'Bonne frequence le matin',
            'Affluence forte vers la gare'
          ],
        ),
        LineRating(
          line: 'L2',
          punctuality: 3.6,
          cleanliness: 4.0,
          safety: 4.1,
          comments: ['Pratique pour ENSA', 'Retards en fin de journee'],
        ),
        LineRating(
          line: 'L3',
          punctuality: 4.0,
          cleanliness: 3.7,
          safety: 4.3,
          comments: ['Dessert bien l hopital', 'Besoin de plus de bus PMR'],
        ),
      ];

  List<ForumTopic> topics() => [
        ForumTopic(
          id: 1,
          category: 'Objets perdus',
          title: 'Sac noir oublie sur L2',
          body: 'Dernier vu entre Faculte et ENSA.',
          createdAt: DateTime.now().subtract(const Duration(hours: 3)),
          flagged: false,
        ),
        ForumTopic(
          id: 2,
          category: 'Info quartier',
          title: 'Deviation pres de Place Al Massira',
          body: 'Circulation lente, privilegier Gare Routiere.',
          createdAt: DateTime.now().subtract(const Duration(hours: 1)),
          flagged: false,
        ),
      ];
}
