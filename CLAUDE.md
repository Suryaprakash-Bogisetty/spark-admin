# Spark admin: working rules

- **Scope**: staff-only web portal for the Spark API `/api/v1/admin/*`. Citizens never use it.
- **Config**: only from `env/<env>.json` via `--dart-define-from-file` (no defaults).
- **Material**: import `package:material_ui/material_ui.dart` (Flutter 3.50).
- **API**: all calls go through `AdminApi` (`lib/core/admin_api.dart`). Errors are `ApiException`; show
  `.display` (message plus request id).
- **Actions**: every moderation action asks for a reason (`askReason`); the server records it in the
  audit log.
- **Language**: English only.
- **Tests**: `flutter analyze` and `flutter test`. Widget tests run the whole portal against the fake
  adapter in `test/portal_test.dart`.
- No Makefile.
