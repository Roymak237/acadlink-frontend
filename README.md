# AcadLink app (Flutter)

Student app for timetables, shared notes, announcements and reports. Admins also get an **Admin** tab for moderation and user management.

Targets: **Android**, **Web**, **Windows**.

## Run

Start the backend first (see [../backend/README.md](../backend/README.md)), then:

```powershell
cd frontend
flutter pub get
flutter run -d chrome      # web
flutter run -d windows     # Windows desktop (needs Visual Studio "Desktop development with C++")
flutter run -d <android>   # Android emulator or device
```

### API address

| Platform | Default |
|---|---|
| Web / Windows | `http://localhost:8000` |
| Android emulator | `http://10.0.2.2:8000` (the host machine) |

To change it, for example for a physical phone on the same Wi-Fi or a deployed server:

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000
flutter build apk --dart-define=API_BASE_URL=https://api.example.com
```

For a phone to reach your PC, start the backend with `--host 0.0.0.0`. Android allows plain `http` only in debug builds, so release builds need `https`.

## Check

```powershell
flutter analyze
flutter test
```

## Layout

```
lib/
  main.dart                 app, theme, providers
  router.dart               routes + sign-in/admin redirects
  config.dart               API base URL
  models.dart               API data classes
  services/api_client.dart  HTTP client (JWT, errors, uploads)
  services/auth_state.dart  login state, saved token
  screens/                  login, timetable, notes, announcements, report, admin
  widgets/common.dart       shared UI helpers
```
