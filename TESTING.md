# Testing & Demo Accounts

Quick reference for running the stack locally and logging in with the seeded demo accounts.
Authoritative seed detail: [docs/api/09-seed-and-migrations.md](docs/api/09-seed-and-migrations.md).

## 1. Run the stack

```bash
# Database: Postgres on DB_PORT (default 5433 in apps/api/.env)
cd apps/api && npm install
npm run seed            # idempotent demo data (12 salons, 16 services, 6 categories)
npm run dev             # http://localhost:3000/api/v1

# Admin panel
cd apps/admin_panel && npm install
npm run dev -- -p 3001  # http://localhost:3001 (API already owns 3000)

# Flutter customer app (web)
cd apps/customer_app && flutter pub get
flutter run -d chrome --web-port=8090 \
  --dart-define=API_BASE_URL=http://localhost:3000/api/v1
```

Health check: `curl -s http://localhost:3000/api/v1/health` → `{"success":true,...}`

## 2. Demo accounts

Seeded by `apps/api/src/seeders/seed.js` (`USERS` + `DEV_DEFAULT_PASSWORDS`).
All four are `isVerified=true` and `isActive=true`.

| Role | Email | Password | Name | Use it for |
|---|---|---|---|---|
| `ADMIN` | `admin@beautysalon.com` | `Admin123!` | Platform Admin | Admin panel: tenants, users, categories, review moderation, settings |
| `SALON_OWNER` | `salon@beautysalon.com` | `Salon123!` | Ayşe Yılmaz | Salon app / owner endpoints: 6 salons (Elegance, Rose Gold, Glam Nail, Smooth Wax, Glamour Hair, Luxe) |
| `SALON_OWNER` | `salon2@beautysalon.com` | `Salon123!` | Fatma Demir | Cross-tenant isolation checks: 6 other salons (Bella, Diamond SPA, Velvet, Zen SPA, Petal, Blossom) |
| `CUSTOMER` | `musteri@beautysalon.com` | `Musteri123!` | Zeynep Kaya | Customer app: discovery, booking, favorites, reviews |

`salon@` and `salon2@` both use `SEED_SALON_PASSWORD`, so they always share the same password.

## 3. Logging in

- **Admin panel** (`http://localhost:3001`): the login form is pre-filled with the admin account in
  development; production builds start empty.
- **Flutter apps**: sign in with the customer or owner account above; the API base URL comes from
  `--dart-define=API_BASE_URL`. Defaults in `lib/app/environment.dart`: web `http://localhost:3000/api/v1`,
  Android emulator `http://10.0.2.2:3000/api/v1`.
- **API directly**:

```bash
curl -s -X POST http://localhost:3000/api/v1/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"email":"admin@beautysalon.com","password":"Admin123!"}'

# then
curl -s http://localhost:3000/api/v1/users/me -H "Authorization: Bearer <accessToken>"
```

Access token lives 15 minutes, refresh token 7 days.

## 4. Password overrides and safety

`SEED_*_PASSWORD` environment variables override the defaults above:
`SEED_ADMIN_PASSWORD`, `SEED_SALON_PASSWORD` (both owners), `SEED_CUSTOMER_PASSWORD`.

With `NODE_ENV=production` the seed **refuses to run** unless all three are set, so no known
admin password ever reaches a deployed environment. Never reuse the demo passwords outside
local development.

## 5. Reset the data

```bash
cd apps/api
npm run seed          # re-run, idempotent, keeps existing rows
npm run seed:reset    # wipe demo data and re-seed from scratch
```

## 6. Verify the accounts still work

```bash
for c in "admin@beautysalon.com:Admin123!" "salon@beautysalon.com:Salon123!" \
         "salon2@beautysalon.com:Salon123!" "musteri@beautysalon.com:Musteri123!"; do
  e="${c%%:*}"; p="${c#*:}"
  curl -s -o /dev/null -w "$e -> %{http_code}\n" -X POST \
    http://localhost:3000/api/v1/auth/login \
    -H 'Content-Type: application/json' \
    -d "{\"email\":\"$e\",\"password\":\"$p\"}"
done
```

Expected: four `200` lines. Last verified 2026-11-12 against the local Postgres instance;
all four returned `200` and the matching role/name.

## 7. Automated tests

| App | Command | Count |
|---|---|---|
| API | `cd apps/api && npm test` | 400 passing (2026-11-12; 388 before multi-service tests) |
| admin_panel | `cd apps/admin_panel && npm test` | 535 (210 node + 325 component, 2026-11-12) |
| customer_app | `cd apps/customer_app && flutter test` | 271 passing (2026-10-26 measurement) |
| salon_app | `cd apps/salon_app && flutter test` | 84 passing (2026-10-26 measurement) |

Run API tests with `npm test` (it passes `--env-file=.env.test`). A bare `mocha` run defaults to
`NODE_ENV=development` and its setup **truncates the dev database** (`beauty_salon`).

Repository gate: `~/.pi/agent/bin/verify.sh` (typecheck + lint, plus test/build in full mode).
