# Salon App

Flutter app for salon owners and staff to manage daily operations, appointments, services, team
members, customer reviews, and salon details.

![Salon owner dashboard with appointment and revenue summaries](../../docs/media/salon-app-dashboard.png)

## Main features

- Review dashboard metrics and upcoming appointments.
- Confirm, complete, or cancel appointments.
- Manage staff, services, working hours, salon profile, and review replies.
- Use light or dark appearance modes.

## Tech stack

Flutter · Riverpod · go_router · Dio · secure local storage.

## Run locally

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://localhost:3000/api/v1
```

For an Android emulator, use `http://10.0.2.2:3000/api/v1` as the API address. The API must be
running; see the [API quick start](../../docs/api/12-quickstart.md).

See the [salon app quick reference](../../docs/salon-app/quick-reference.md) for implementation
details.
