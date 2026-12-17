# Smart Krishi

Smart Krishi is split into an independently runnable FastAPI backend and a Flutter client. Crop guidance and disease treatment guidance work offline; plant disease image classification runs through the backend API. Authentication, marketplace, reviews, seller analytics, disease-history sync, weather access, and agriculture news also use the API.

## Project layout

```text
backend/
  app/
    api/routes/       FastAPI endpoints and auth dependencies
    core/             Environment configuration
    database/         SQLAlchemy sessions and Alembic migrations
    models/           Persistence models
    schemas/          Request/response validation
    services/         Auth, marketplace, and payment logic
  tests/
  trained_model/     ONNX plant disease model and class labels
  main.py
  requirements.txt
frontend/
  lib/core/           App configuration, API client, local storage, routing
  lib/features/       Feature-first screens, repositories, and models
  assets/             Offline farm guides, branding, and animations
  pubspec.yaml
```

## Run the backend

Python 3.10+ is supported. From the project root:

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements-dev.txt
cp .env.example .env
```

Edit `backend/.env` before running. For local development, the default database is persistent SQLite. To use the existing Supabase PostgreSQL database, set `DATABASE_URL` to its **PostgreSQL connection string** (not its public URL or anon key). The initial Alembic migration creates additive `app_*` tables and reuses the existing `seller_reviews` table; it does not drop or rewrite legacy tables.

```bash
alembic upgrade head
uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

Verify the server at `http://127.0.0.1:8000/health`; interactive API documentation is at `/docs`.

### Authentication and provider configuration

- Buyers can register and sign in with email/password. Seller registration and
  buyer-to-seller upgrades require shop name, a 9-digit PAN, and a verified
  email. A six-digit email code is single-use, expires after 24 hours, allows
  five verification attempts, and is limited to three sends per email per day.
  A seller can switch back to buyer without removing their saved shop details.
- Configure Gmail delivery in `backend/.env` with `SMTP_HOST=smtp.gmail.com`,
  `SMTP_PORT=587`, `SMTP_USER` (or `SMTP_USERNAME`), `SMTP_FROM_EMAIL`, and a
  Gmail app password in `SMTP_PASSWORD`. TLS is required
  (`SMTP_USE_TLS=true`). Verification codes are entered directly in the app;
  no browser verification link is used. SMTP credentials and `SECRET_KEY` must
  remain backend-only.
- In development, `OTP_PROVIDER=console` sends no SMS; a one-time code is written to the backend terminal. `OTP_DEV_CODE` may be set locally to make the code predictable. The code is never returned by the API.
- Production startup rejects console OTP and requires Twilio Verify (`OTP_PROVIDER=twilio` and the three `TWILIO_*` values), a unique random `SECRET_KEY`, an HTTPS API URL, and complete SMTP settings. Keep backend secrets only in `backend/.env`.
- Set `OPENWEATHER_API_KEY` on the backend to enable live forecasts. Without it, the API reports weather as unavailable and the app labels its local fallback as an estimate.
- Android/iOS display eSewa's hosted UAT checkout inside SmartKrishi and show success only after backend status verification. Development uses merchant code `EPAYTEST` and the public UAT signing key. Test wallet: ID `9711111111` (or `9711111112` / `9711111113`), password `Test@123`, MPIN `1122`, and login verification token `123456` if prompted. The backend must be able to reach eSewa's UAT status API; a timeout is reported as a verification error and never treated as a successful payment. Set the frontend `API_BASE_URL` to an address reachable from the device; for the Android emulator use `http://10.0.2.2:8000`. Development checkout callbacks use that same host; production uses `PUBLIC_API_BASE_URL`. Production requires your merchant `ESEWA_SECRET_KEY`, not the UAT key. See [eSewa ePay documentation](https://developer.esewa.com.np/pages/Epay) and [UAT credentials](https://developer.esewa.com.np/pages/Test-credentials).

## Run the Flutter app

```bash
cd frontend
flutter pub get
flutter run -d chrome
```

For a local run, copy the public client configuration template if needed:

```bash
cp .env.example .env.client
```

`.env.client` is ignored by Git and must contain public settings only. Never put secrets in Flutter client configuration.

The client uses the following default API addresses:

- Android emulator: `http://10.0.2.2:8000`
- iOS simulator, desktop, and web: `http://127.0.0.1:8000`
- Physical devices / deployed builds: set a reachable API URL, preferably HTTPS, with `--dart-define=API_BASE_URL=https://api.example.com`.

For an Android emulator, start the backend with `--host 0.0.0.0`; debug Android builds allow cleartext HTTP for local development while release builds do not. For a physical device, use the development machine's LAN address (and allow the port through its firewall), or use HTTPS. CORS is restricted to configured origins outside development.

`frontend/.env.client` contains only public client settings. The previous `frontend/.env` is not loaded or bundled by Flutter; do not copy server secrets into the client.

## Validation

```bash
cd backend
.venv/bin/pytest
.venv/bin/alembic upgrade head

cd ../frontend
flutter analyze
flutter test
```

The FastAPI integration tests cover email/password registration and login, single-use seller verification, role changes, OTP/JWT compatibility, refresh-token rotation and revocation, product search/filter combinations, product publishing, pending orders, eSewa signing, and RSS parsing. Alembic migrations should be run with `alembic upgrade head`; Flutter tests include API-client token attachment, refresh, error handling, backend news parsing, plus the existing widget and feature tests.

## Data migration notes

The backend is additive to the existing Supabase schema. The existing `seller_reviews` table remains in use, and other legacy tables (including `farmer_profiles`, `disease_scans`, and `sync_events`) are left intact. Existing device-local SQLite profiles, products, orders, and scan history remain on each device; the project does **not** automatically bulk-copy device databases or remap Supabase Auth identities into the new JWT identity store. New data is stored in the FastAPI tables. Configure the Supabase database URL before running the migration if Supabase is to be the new server-side store.

## Feature boundaries

- Marketplace products, orders, reviews, and seller analytics are API-backed. Product photos are uploaded to the backend.
- The marketplace supports case-insensitive partial search across product and seller/shop names, category filters, and combined minimum/maximum price filters.
- Phone OTP is delivered by the backend provider; local development codes are logged only on the backend.
- Disease images are sent to the backend `/api/v1/disease/scans/predict` endpoint, which runs the ONNX model stored under `backend/trained_model/`. Scan metadata is saved locally and synced when an authenticated API is available.
- Crop-advisor guides and disease treatment guidance remain bundled/offline. The backend fetches allow-listed RSS feeds so web clients do not depend on third-party CORS behavior.
- Flutter's local SQLite remains for offline profile/scan/cache behavior. It is not a second source of truth for newly published marketplace listings or paid orders.
