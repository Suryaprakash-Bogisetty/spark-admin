# Spark admin portal

Web portal for the Spark team (moderators and admins). It is a separate project from the app
(`../spark-frontend`) and talks to the same API (`../spark`, `/api/v1/admin/*`).

| Page | What staff do |
|---|---|
| Dashboard | Open reports, open appeals, suspended accounts, decisions in the last 24 h |
| Reports | Queue of reported posts / comments / stories / accounts, most-reported first; filter Open / Actioned / Dismissed |
| Item | Preview (incl. removed content and photos), every report, history; **Remove**, **Restore**, **Suspend / Unsuspend** the owner, **Dismiss** |
| Users | Find by username, name or full mobile number; account detail, recent posts, decisions; suspend; set role (admins) |
| Appeals | User appeals against removals; **Overturn** (restores) or **Keep** |
| Audit log | Every staff decision, newest first |
| Issues | Civic issues with no office (**Route** to one), overdue issues, or all |
| Gov staff | Government employee requests: check the proof photo, **Approve** (links the account to its office; it then gets the office inbox in the app) or **Reject** |
| Offices | Add / edit government offices: name, department, area (a location and everything under it), categories it handles, active |

Every action asks for a reason, which is stored in the audit log.

## Who can sign in

- **Sign-in**: the same mobile number + code as the app. On a number with several accounts, pick the
  staff account.
- **Role**: the account needs role MODERATOR or ADMIN; others see "not part of the Spark team".
  Grant the first admin on the server:

```bash
cd ../spark && docker compose exec api python -m spark_api.jobs grant-role <username> ADMIN
```

After that, admins give roles from Users → account → Role.

## Run

```bash
cp env/dev.json.example env/dev.json        # API_BASE_URL of the Spark API
flutter pub get
flutter run -d web-server --web-port 8097 --dart-define-from-file=env/dev.json
# or: flutter build web --dart-define-from-file=env/dev.json && python3 -m http.server 8097 --directory build/web
```

The API must allow the portal's origin (`CORS_ALLOWED_ORIGINS` in `../spark/.env`).

## Test

```bash
flutter analyze
flutter test
```

## Notes

- **Language**: English only (staff tool).
- **Tokens**: kept in browser local storage, since the portal runs over plain HTTP in development.
  Serve it over HTTPS before real use.
