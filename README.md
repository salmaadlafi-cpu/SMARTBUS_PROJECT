# SmartBus - Systeme Complet

Application de transport public web avec Flutter Web, API Node.js + Express et module IA Python.

## Contenu

| Dossier/Fichier | Description |
|---|---|
| `smartbus_mobile/` | Application Flutter Web passager |
| `backend_node/` | API REST Express |
| `ai_service/` | Service IA FastAPI + scikit-learn |
| `smartbus_api.py` | Ancien backend FastAPI/PostgreSQL conserve |
| `smartbus_frontend.html` | Ancien frontend HTML conserve |

## Lancer avec Docker

Depuis la racine:

```powershell
docker compose up --build
```

Services:

- API Node.js: http://localhost:3000/health
- IA Python: http://localhost:5001/health
- Ancienne API FastAPI: http://localhost:8000/docs
- Ancien frontend web: http://localhost:8080/smartbus_frontend.html

Arreter:

```powershell
docker compose down
```

## Lancer l'app web Flutter

Garde Docker lance, puis:

```powershell
cd smartbus_mobile
flutter pub get
flutter run -d chrome
```

URL API par defaut dans Flutter:

```text
http://localhost:3000
```

Build web statique:

```powershell
cd smartbus_mobile
flutter build web
```

La sortie est dans:

```text
smartbus_mobile/build/web
```

## Endpoints Node.js

| Methode | Endpoint | Description |
|---|---|---|
| GET | `/buses` | Bus avec coordonnees live simulees |
| GET | `/stops` | Arrets proches |
| GET | `/eta?busId=1&stopId=1` | ETA classique |
| GET | `/predict?distance=750&timeOfDay=17` | ETA classique + ETA IA |
| GET | `/route?start=Centre&destination=ENSA` | Planification de trajet |
| GET | `/search?q=ensa` | Suggestions autocomplete |
| GET | `/dashboard` | Favoris, historique, alertes |
| POST | `/chatbot` | Chatbot simple |

Example:

```powershell
curl -X POST http://localhost:3000/chatbot -H "Content-Type: application/json" -d "{\"message\":\"Which bus goes to ENSA?\"}"
```

## Module IA

`ai_service/app.py` entraine au demarrage une regression lineaire simple.

Inputs:

- `distance`
- `time_of_day`

Output:

```json
{
  "eta_ai": 7,
  "reason": "traffic detected"
}
```

Node.js appelle ce service depuis `/predict`.
