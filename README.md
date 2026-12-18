# GarageRunner Mobile

Flutter mobile app for GarageRunner: garages, workshops and their staff.
It mirrors the GarageRunner web dashboard (`garagerunner-dashboard`).

> Being converted from the FurrCrew partner app (`furrpartner-mobile`). Branding
> is GarageRunner; most screens and the backend are still FurrCrew's until each
> one is moved over (see `docs/screen-map.md`).

## Features

- **Phone + OTP sign-in** — SIM auto-detect to prefill the number, SMS code
  verification, persisted session across launches.
- **Home dashboard** — today's schedule, quick actions, attendance check-in.
- **Appointments** — list, detail, and new-appointment flow with service
  selection.
- **Calendar** — day/week views of bookings.
- **Clients & pets** — client list, client detail, pet detail, and pet/client
  actions (notes, bookings).
- **Checkout & payments** — service ledger, payment panel, checkout sheets.
- **Settings** — profile, roles, tax, attendance.
- **Workspaces** — switch between the businesses you belong to; menu items
  respect per-workspace access.

## Tech stack

- Flutter / Dart (`sdk: ^3.11.0`)
- [Riverpod](https://riverpod.dev) for state management
- [Dio](https://pub.dev/packages/dio) + `cookie_jar` / `dio_cookie_manager` for
  HTTP with a persistent cookie session
- `shared_preferences`, `path_provider` for local persistence
- `smart_auth`, `permission_handler` for SIM number detection and runtime
  permissions
- `geolocator`, `image_picker` for check-in location and photos
- `flutter_svg`, `lucide_icons_flutter` for icons

## Project layout

```
lib/
  core/
    api/        # ApiClient (Dio, cookies, CSRF, session refresh), ApiConfig
    storage/    # Local session persistence
    theme/      # Colors, theme
    widgets/    # Shared widgets (buttons, menus, pinned bar)
    location/ media/ permissions/
  features/
    auth/       # Login screen, auth store, auth API
    home/       # Dashboard
    appointments/
    calendar/
    clients/    # Clients, pets, detail screens
    checkout/   # Ledger, payments
    settings/   # Profile, roles, tax, attendance
    session/    # Session + workspace state
    shell/      # App shell, drawer, workspace switcher, nav access
  main.dart
```

Each feature follows the same pattern: an `*_api.dart` for HTTP calls, a
`*_store.dart` Riverpod notifier for state, and screens/widgets for UI.

## Configuration

Which data you see depends on the number you sign in with:

| Number | Code | Data |
| --- | --- | --- |
| 9988776655, 9458201982 | 9876, 4321 | Sample data, on the phone; nothing reaches the server |
| 9123456789 | 9876 | The GarageRunner backend (its test login, seeded as the owner) |
| Any other | sent by SMS | The GarageRunner backend |

The backend's address is given at build time. For local development, copy
`config/dev.example.json` to `config/dev.json` (git-ignored), put in your
computer's address on the Wi-Fi (`ipconfig`), start the backend with
`--host 0.0.0.0`, and run:

```sh
flutter run --dart-define-from-file=config/dev.json
```

On the Android emulator the address is `http://10.0.2.2:8000`. Debug builds
allow plain `http://`; release builds need `https://`. Without an address,
only the sample-data numbers can sign in. Areas not wired to the backend yet
show sample data whatever the number.

## App icon

The launcher icons come from `assets/images/logo_mark.svg`:

```sh
flutter test tool/icons/render_mark_test.dart   # renders build/logo_mark.png
python tool/icons/make_icons.py                 # writes Android + iOS sizes
```

## Getting started

Requires Flutter 3.11+ (Dart `^3.11.0`).

```sh
flutter pub get
flutter run                 # debug, dev backend
flutter test                # run the test suite
flutter build apk           # release Android build
flutter build ipa           # release iOS build
```

Android needs the `INTERNET` permission (already in the manifest) plus the
runtime permissions declared there for phone number, photos, and location.

## Testing

Tests live in `test/` and use a fake API server harness
(`test/support/fake_server.dart`) so no real backend is needed:

```sh
dart test                    # or: flutter test
```

`test/live_data_test.dart` exercises the real API and is skipped unless a
backend is reachable.
