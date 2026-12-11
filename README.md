# Terminal Messenger

A small, layered messaging application with separate Python/Tkinter user and admin clients and a Dart REST API. Only the Admin Authentication window is frameless; the User interface and Admin Dashboard use normal window borders. A dedicated SQLite user-account database is separated from the messaging database for messages, audit records, settings, and the admin archive.

The supplied diagrams were not available in the workspace; this implementation follows the layers and modules described in the request:

- **Presentation:** separate `frontend/user_app.py` and `frontend/admin_app.py` screens.
- **Application:** Dart authentication, messaging, device verification, emergency access, and retention services.
- **Data:** SQLite tables managed by the Dart backend.

## Requirements

- Dart SDK 3.3 or later
- Python 3.10 or later with Tk/Tcl (normally included with Python on Windows)
- Internet access for the first Dart dependency download

## Configure and run

### One-command launcher (Windows)

From PowerShell, run:

```powershell
cd C:\Users\junju\OneDrive\Documents\CODE\messaging_app
powershell -ExecutionPolicy Bypass -File .\start.ps1
```

This creates the frontend virtual environment if needed, installs its dependencies, prepares the Dart backend, opens the backend in a separate PowerShell window, and launches the User interface. To launch the Admin interface instead:

```powershell
powershell -ExecutionPolicy Bypass -File .\start.ps1 -Mode admin
```

Keep the backend window open while using the app. The launcher's execution-policy bypass applies only to that invocation.

1. A local `messaging_app\backend\.env` is included with a generated admin password and encryption key. Read that file for the admin login credentials. It is ignored by Git and must not be shared. If setting up a fresh copy without `.env`, copy `.env.example` to `.env`, then set a unique admin password and generate a random 32-byte base64 encryption key. For example:

   ```powershell
   py -c "import secrets,base64;print(base64.b64encode(secrets.token_bytes(32)).decode())"
   ```

   Put the resulting string in `APP_ENCRYPTION_KEY`. Do not commit `.env`.

2. Start the Dart API:

   ```powershell
   cd messaging_app\backend
   dart pub get
   dart run bin\server.dart
   ```

   The API listens on `127.0.0.1:8080` by default. Keep it on loopback for local use. For network deployment, terminate HTTPS at a trusted reverse proxy and restrict network access.

3. In a second PowerShell window, start the Python user interface:

   ```powershell
   cd messaging_app\frontend
   python -m venv .venv
   .\.venv\Scripts\python.exe -m pip install -r requirements.txt
   .\.venv\Scripts\python.exe main.py user
   ```

   Start the independent admin interface with:

   ```powershell
   .\.venv\Scripts\python.exe main.py admin
   ```

   If `python` is not recognized in PowerShell, use the full path to your Python executable for the first command. A project virtual environment is used so packages are not installed into a system-managed Python.

   Both clients use `MESSENGER_API_URL` when set; otherwise they use `http://127.0.0.1:8080/api`.

## First use

1. Create a user account in the User window. Its device starts as **pending**.
2. Sign in to the Admin window using `ADMIN_USERNAME` and `ADMIN_PASSWORD` from `backend\.env`.
3. Select the user's device and approve it. The user can then sign in again and use messaging.
4. Choose a contact from the user list, refresh to receive messages, and send a message.

The admin account's first device is automatically trusted. Admins can update message and archive retention periods. Messages are encrypted at rest with AES-256-GCM; password verifiers use PBKDF2-HMAC-SHA256. Sessions are opaque bearer tokens stored as hashes and expire after 12 hours.

## Admin controls

- **Devices:** list, approve, or revoke a user's registered devices.
- **Retention:** configure message and archive retention in days. A background job purges expired messages and archives every minute.
- **Emergency access:** enter a user ID, a justification, and a short duration (1–60 minutes) to create a scoped, audited grant. The admin can then archive that user's messages under the grant. Grant creation and archive actions are written to the audit log.
- **Archives:** view archive metadata; use the active grant to view encrypted message bodies. Viewing archived content is also audited.

Emergency access is intentionally explicit and time-limited. There is no general admin message-browsing endpoint. An archive is created only after a grant and records the granting admin and justification.

## Test the modules

Run the backend's automated checks from `messaging_app\backend`:

```powershell
dart analyze
dart test
```

For a manual end-to-end check, run both clients and:

1. **Authentication:** attempt registration with a password shorter than 12 characters (it should be rejected), then register with a valid password and sign in. The new device should be pending and its messaging API access denied.
2. **Device verification and RBAC:** sign in to the Admin window, approve the pending device, then use **Check Device Status** or sign in again. The User window should gain messaging access; admin credentials must only work in the separate admin interface.
3. **Messaging:** register and approve a second user, select them in the first user's contact list, send a message, then select the first user in the second window and refresh. The message should arrive with its original text.
4. **Auto delete:** change message and archive retention in the Admin dashboard. The backend runs cleanup every minute and deletes records older than their configured retention period. The `retention_test.dart` test verifies that expired rows are removed while current rows remain.
5. **Emergency access and archives:** create a grant with a justification for a user, archive that user's messages, then view the authorized archive while the grant is active. The archive tab lists metadata; grant-gated viewing decrypts message bodies and writes an audit entry.

## API overview

All paths below are under `/api`. Authenticated requests use `Authorization: Bearer <token>`.

| Method | Path | Access |
|---|---|---|
| POST | `/auth/register`, `/auth/login`, `/auth/logout` | Public / session |
| GET | `/auth/session` | Authenticated session |
| GET | `/users` | Verified user |
| GET, POST | `/messages?peer_id=...`, `/messages` | Verified user |
| GET | `/admin/devices` | Admin |
| PATCH | `/admin/devices/{device_id}` | Admin |
| GET, PATCH | `/admin/settings` | Admin |
| POST | `/admin/emergency-grants` | Admin |
| POST | `/admin/emergency-grants/{grant_id}/archive` | Admin |
| GET | `/admin/emergency-grants/{grant_id}/archives` | Admin with active grant |
| GET | `/admin/archives` | Admin |

`GET /health` is an unauthenticated liveness check. API errors use JSON with an `error` field. The default local setup uses plain HTTP only on loopback; do not expose it directly to an untrusted network.

## Data and privacy notes

SQLite is suitable for a single-host deployment and both databases' directory is created automatically. Account, device, and session records are stored in `USER_DATABASE_PATH`; messages, settings, emergency grants, audit records, and archives are stored in `DATABASE_PATH`. Back up both databases and the encryption key together; losing the key makes stored message and archive bodies unreadable. Keep the `.env` and database files out of source control and restrict filesystem permissions. This is a functional starter application, not a substitute for a deployment security review or regulated-data compliance assessment.

Users can register through the UI; the configured admin is created on first backend startup. Set a new unique admin password and keep the encryption key secret before using real data.
