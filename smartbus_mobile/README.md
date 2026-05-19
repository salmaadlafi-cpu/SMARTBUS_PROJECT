# SmartBus Web

Application Flutter Web voyageurs pour la flotte de bus de Beni Mellal.

## Stack

- Flutter 3.22+ cible Web/Chrome
- `flutter_map` + OpenStreetMap pour la carte live sans cle proprietaire
- `http` avec timeouts courts pour API REST Node.js
- `shared_preferences` pour favoris, preferences, incidents et cache offline
- Polling optimise 5 s pour les positions bus, pret a remplacer par WebSocket

## Structure

```text
lib/
  core/       theme, configuration API, chaines i18n legeres
  models/     objets domaine voyageurs
  screens/    experiences feature-based: live, recherche, arrets, itineraire, profil
  services/   API/cache, live polling, preferences passager, contexte local Beni Mellal
  widgets/    composants reutilisables et etats UI
docs/
  components.md
```

## Fonctionnalites voyageurs

- Carte temps reel des bus et arrets avec marqueurs PMR.
- ETA par arret, compte a rebours et comparaison estimation classique/IA.
- Integration live via `LiveBusService`: polling HTTP optimise 5 s, encapsule pour remplacer par WebSocket sans toucher l UI.
- Favoris d'arrets avec sauvegarde locale et point de synchronisation cloud.
- Notifications personnalisees X minutes avant arrivee.
- Mode hors ligne: cache des arrets et horaires theoriques, affichage degrade si API indisponible.
- Signalement d'incidents avec description, chemin photo WebP/local et geolocalisation Beni Mellal.
- Toggle automatique horaires normaux/Ramadan avec estimation annuelle.
- Widget meteo Beni Mellal avec alertes orages.
- i18n: francais par defaut, Darija et Tamazight via `AppStrings`.
- Notation 1-5 par ligne et mini-forum local avec moderation basique.
- Cache API stale-while-revalidate sur arrets, dashboard et plans d itineraire.

## Design system

- Bleu institutionnel `#1E3A8A`, vert validation `#10B981`, rouge alerte `#EF4444`.
- Theme clair/sombre complet via `AppTheme`.
- Rayon de carte 8 px, touch targets 48 dp, Material 3.
- Composants documentes par usage:
  - `BusStatusBadge`: statut retard/a l'heure accessible TalkBack/VoiceOver.
  - `StopCard`: carte arret reutilisable, favoris, ETA et PMR.
  - `SkeletonBox`: chargement anime 200-300 ms compatible listes lentes.
- Documentation complete: `docs/components.md`.

## API

Base URL par defaut:

```text
Web/desktop: http://localhost:3000
Android si reutilise plus tard: http://10.0.2.2:3000
```

Endpoints consommes:

- `GET /buses`
- `GET /stops`
- `GET /eta?busId=&stopId=`
- `GET /predict?distance=&timeOfDay=`
- `GET /route?start=&destination=`
- `GET /search?q=`
- `GET /dashboard`
- `POST /incidents` optionnel, fallback local si absent

Le live est volontairement isole dans `services/live_bus_service.dart`. Le backend de demonstration ne fournit pas encore de socket native; l app utilise donc un polling court, centralise et remplacable par `web_socket_channel` des que `/ws/buses` est expose.

## Setup

```bash
flutter pub get
flutter run -d chrome
```

Backend requis avant de lancer le web:

```bash
cd ..
docker compose up -d --build node_api ai
cd smartbus_mobile
flutter run -d chrome
```

Build web statique:

```bash
flutter build web
```

Le build sort dans `build/web/` et peut etre servi par n importe quel serveur statique.

Tests:

```bash
flutter test
flutter analyze
```

## Conventions

- Garder la logique reseau dans `services/`.
- Ajouter les nouveaux ecrans dans `screens/` et extraire les composants partages dans `widgets/`.
- Toujours fournir un etat degrade pour la 3G/4G intermittente.
- Garder les couleurs semantiques dans `AppTheme`: bleu institutionnel, vert validation, rouge alerte.
- Tester les composants critiques et la logique locale avant d ajouter des integrations natives.
- Ne pas ajouter paiement, billettique ou donnees bancaires.
