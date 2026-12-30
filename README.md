# Fieldlog

A two-screen Android shop visit log built with Flutter Material 3, SQLite, Node.js and MySQL. The orange theme follows the phone's light or dark setting.

## One-command start on Windows

Install Node.js 22+, XAMPP with MariaDB (or run MySQL locally), Flutter with Dart 3.12+ and the Android SDK. Connect one Android device with debugging enabled. From the repository root in PowerShell run

```powershell
.\start.ps1 -WithApp
```

For the **backend only**, run ` .\start.ps1 `. Use ` .\start.ps1 -Check ` to initialize and verify the database without starting the API. If PowerShell blocks local scripts, use `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\start.ps1` after reviewing the file.

The script installs missing Node dependencies, starts XAMPP MariaDB if necessary, sets up the database and verifies the visits table. It reuses an existing `server/.env` and never resets a password. With no file, it creates a dedicated random local account and saves credentials in that ignored file. Preserve the file between runs. The default first-run admin is local XAMPP root with an empty password. For other installations set `FIELDLOG_ADMIN_USER` and `FIELDLOG_ADMIN_PASSWORD` privately in the terminal environment before initial setup. Use `-Xampp D:\xampp` for another installation or `-Port 3307` for a different configured database port on first run.

Stop older API versions before upgrading. A running API with a healthy `GET /health` is reused. Ctrl+C stops a newly launched API. With `-WithApp`, quitting Flutter also stops the API it launched. MySQL stays running. Use a trusted private network and synthetic data only.

## Run Android separately

Use Flutter with Dart 3.12 or later, Android SDK and an Android device with USB debugging. From the repository root run

```sh
flutter pub get
flutter devices
flutter run
```

You can start offline. Tap **Log visit**, enter a shop and select an outcome. Notes are optional. Force-stop and reopen to check persistence.

## Manual API setup for other platforms

Use Node 22 and a running MySQL or MariaDB instance on the PC. In a database admin console, replace the password placeholder before running

```sql
CREATE DATABASE fieldlog CHARACTER SET utf8mb4;
CREATE USER 'fieldlog'@'127.0.0.1' IDENTIFIED BY 'REPLACE_WITH_LOCAL_PASSWORD';
GRANT CREATE, INSERT, UPDATE, SELECT ON fieldlog.* TO 'fieldlog'@'127.0.0.1';
```

In `server/`, create a private `.env` file containing

```ini
DB_USER=fieldlog
DB_PASSWORD="REPLACE_WITH_LOCAL_PASSWORD"
DB_PORT=3306
```

From that folder run

```sh
npm ci
node --env-file=.env index.js
```

The server creates its table on startup. Use a trusted private Wi-Fi network with one Fieldlog server. Allow inbound UDP 8788 and TCP 8787 on the PC for that network only. Keep MySQL local. The phone broadcasts a discovery request when uploads are pending and uses the first matching reply. Tap sync or pull down to retry immediately.

If Wi-Fi isolates clients or blocks broadcast, use a reachable PC address with `flutter run --dart-define=API_HOST=192.168.1.20` (replace the example). For Android Studio's emulator use `flutter run --dart-define=API_HOST=10.0.2.2`.

**Demo only.** Discovery is unauthenticated and HTTP is unencrypted. Use synthetic data. A device on the LAN could impersonate the server.

## Sync and verification

SQLite stores the UUID, timestamp and pending state before the form closes. The list uses the phone's local calendar day. Sync includes older pending rows and runs on launch, resume, save and every 20 seconds while active. An interrupted batch resumes from outstanding rows on the next attempt. The server uses the UUID as a primary key so a lost response can safely be retried. Sync is upload-only. Clearing app data removes local history.

Run `flutter analyze` and `flutter test` from the root. For a manual check, save two visits with Wi-Fi off, restart, reconnect and confirm both badges change to Synced. Check the database with `SELECT * FROM fieldlog.visits;`.

## Next steps

Pair each phone with an authenticated HTTPS server, add background retries with backoff, handle permanent validation errors separately, and test network changes on physical devices. Add optional shop photos with a durable upload queue. Built with Codex.
