# Fieldlog

A two-screen Android shop visit log built with Flutter Material 3, SQLite, Node.js and MySQL. The orange theme follows the phone's light or dark setting.

**[Watch the 21-second phone demo](https://github.com/Abhishekbhat014/fieldlog-offline/raw/refs/heads/main/docs/fieldlog.mp4)** · [Recording in this repository](docs/fieldlog.mp4)

| Log a visit | Pending after restart | Synced automatically |
| --- | --- | --- |
| <img src="docs/form.jpg" width="240" alt="Order placed with a shop photo and delivery note"> | <img src="docs/restarted.jpg" width="240" alt="Pending visit recovered from SQLite"> | <img src="docs/synced.jpg" width="240" alt="One synced visit with its storefront photo"> |

Recorded on a Moto G86 Power 5G. The demo build prefilled fictional text and used a generated storefront via **Sample** to keep the phone's gallery private. The regular app starts with a blank form and offers **Shop photo** (camera) and **Gallery**. The recording cuts out the force-stop and relaunch and shortens the wait for retry.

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

You can start offline. Tap **Log visit**, enter a shop and select an outcome. Optionally add a note and one storefront photo. Tap **Save visit**. Force-stop and reopen to check persistence.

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

```mermaid
flowchart LR
    A[Visit form] --> B[(SQLite on phone)]
    B --> C[Today's visits]
    B --> D[Pending uploads]
    D --> E[Node API]
    E --> F[(MySQL transaction)]
    F -->|Commit confirmed| G[Mark synced locally]
    G --> B
```

The phone compresses the image to JPEG without EXIF metadata and limits it to 750,000 bytes. SQLite schema v2 adds a nullable photo column without deleting existing visits. A single local insert saves both the text and the photo. Pending uploads load the image for one visit at a time. The API writes `visits` and `visit_photos` in one transaction. A photo visit needs a matching ID and explicit photo confirmation to leave the queue. Restart older API versions before using photos.

SQLite stores the UUID, timestamp and pending state before the form closes. The list uses the phone's local calendar day. Sync includes older pending rows and runs on launch, resume, save and every 20 seconds while active. An interrupted batch resumes from outstanding rows on the next attempt. The server uses the UUID as a primary key so a lost response can safely be retried. Sync is upload-only. Clearing app data removes local history.

Run `flutter analyze` and `flutter test` from the root. For a manual check, save two visits with Wi-Fi off, restart, reconnect and confirm both badges change to Synced. Check the database with `SELECT * FROM fieldlog.visits;`.

### Checks performed

- Flutter analysis passed. Three tests cover form validation, retry after a lost acknowledgement and incomplete photo acknowledgements.
- Installed and launched the standard debug APK on a physical Android phone.
- In an isolated demo installation, saved a visit while the API was unreachable, force-stopped the app and confirmed the pending photo survived a cold start. Restored API access through USB port forwarding and observed automatic sync. MariaDB held one matching visit and a 283,726-byte JPEG.
- The device test used a fixture at the picker boundary. Live camera capture, gallery selection and Wi-Fi discovery still need a separate manual check.

## Next steps

I would first pair each phone with an authenticated HTTPS server before collecting real shop data. The next reliability improvement would be Android WorkManager with backoff so a pending visit can upload after the agent closes the app. A permanently rejected visit should also be isolated so it cannot delay later uploads.

Built with Codex.
