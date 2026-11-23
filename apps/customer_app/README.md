# Customer App

Flutter app for customers to discover beauty salons, browse services, book appointments, save
favorites, and review completed visits.

![Customer app home screen showing salon discovery and service categories](../../docs/media/customer-app-home.png)

## Main features

- Discover salons and browse service categories.
- Choose a salon, service, staff member, and available appointment time.
- View upcoming and past appointments, manage favorites, and write reviews.
- Switch between light and dark themes.

## Tech stack

Flutter · Riverpod · go_router · Dio · GetIt/injectable · secure local storage.

## Run locally

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://localhost:3000/api/v1
```

For an Android emulator, use `http://10.0.2.2:3000/api/v1` as the API address. The API must be
running; see the [API quick start](../../docs/api/12-quickstart.md).

More implementation details are in the [customer app guide](../../docs/customer-app/README.md).
