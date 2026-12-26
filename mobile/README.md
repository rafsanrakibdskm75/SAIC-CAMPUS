# SAIC CAMPUS mobile

The Flutter application provides student and teacher experiences through role-based navigation.

## Development

Use Flutter 3.50.1 and its bundled Dart SDK. From this directory run

```sh
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=API_BASE_URL=http://localhost:3001/api/v1
```

Set the API address to one reachable from your device. Android emulators typically reach the host via `10.0.2.2`. The default URL and override are defined in `lib/core/config/app_config.dart`.

## Structure

- `lib/app/` contains app setup, routing and SAIC themes.
- `lib/features/` contains feature screens and their data and state layers.
- `lib/core/` contains shared widgets, configuration and services.
- `lib/l10n/` contains localization resources.
- `test/` contains unit and widget tests.

Riverpod manages state, GoRouter handles navigation, and Dio handles API requests. Reuse the existing SAIC tokens and widgets when changing screens.

## Push notifications (Firebase / APNs)

Push remains disabled safely (`notConfigured`) until real Firebase project files
are supplied. To enable it:

1. Create/select a Firebase project and register the Android app
   `edu.saic.campus.saic_campus`.
2. Download `google-services.json` into `android/app/` (gitignored). The build
   automatically applies the Google Services Gradle plugin only when this file
   exists, so debug/CI builds without it stay green.
3. For iOS, upload your APNs key in Firebase, add `GoogleService-Info.plist` to
   the Runner target (gitignored), enable Push Notifications and Remote
   Notifications background mode.
4. On the backend, set `FCM_SERVICE_ACCOUNT_JSON` (or
   `FCM_SERVICE_ACCOUNT_PATH`) and schedule
   `php scripts/process-push-queue.php --limit=50` every minute.
