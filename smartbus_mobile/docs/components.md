# SmartBus Mobile Components

## BusStatusBadge

Displays operational status for a bus with WCAG-friendly validation and alert colors.

- Inputs: `status`
- Accessibility: exposes a semantic label for TalkBack and VoiceOver
- Use for: cards, map bottom sheets, ETA details

## StopCard

Reusable stop row with PMR marker, favorite action and ETA action.

- Inputs: `BusStop`, `favorite`, `onFavorite`, `onEta`
- Touch targets: icon buttons use the app theme 48 dp minimum
- Use for: dashboard favorites, stops tab, offline stop lists

## SkeletonBox

Animated loading block used while network requests resolve.

- Animation: 900 ms fade pulse, compatible with 200-300 ms screen transitions
- Use for: bootstrap loading, large list placeholders

## Feature Screens

- `DashboardScreen`: live map, countdown, local context, incident report, community.
- `StopsScreen`: lazy stop list and cached schedule summary.
- `PlannerScreen`: optimal itinerary with transfer count.
- `ProfileScreen`: notification preferences, language, passenger alerts.
