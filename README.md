# HR Hiring Management System

One hiring workflow from request to onboarding: HR raises a hiring request, the request passes OD, Training and Final approval, an approved request becomes a vacancy, candidates apply with a CV, rule-based screening explains the match, HR moves applicants through a configurable pipeline, interviews with scorecards, offers, and a training plan for the new hire.

* **Backend:** ASP.NET Core (.NET 10) Web API with ASP.NET Core Identity, JWT and rotating refresh tokens, EF Core on SQL Server.
* **Client:** one Flutter codebase for Android, iOS and Web.
* **Roles:** Admin, HR and Candidate. OD, Training and Final approval are permissions on HR accounts. There is no public HR registration.

| Document | Contents |
|---|---|
| [docs/SETUP.md](docs/SETUP.md) | Configuration, running and building for each platform |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Components, workflow rules, database schema, Flutter structure |
| [docs/API.md](docs/API.md) | Endpoint reference |
| [docs/SECURITY.md](docs/SECURITY.md) | Authentication, authorization, files, tokens, email honesty |
| [docs/TESTING.md](docs/TESTING.md) | Test suites and the latest results |
| [FINAL_REPORT.md](FINAL_REPORT.md) | Completion report: what is done and tested, untested, blocked, not implemented |
| [AUDIT_REPORT.md](AUDIT_REPORT.md) | The audit of the original project |
| [branding/](branding/) | The approved logo (do not modify) |

## One click: run everything and share a public link

Double-click **`START_HR_HIRING.cmd`**. It works on this PC or a brand-new one:

1. Checks for the .NET SDK (10 or newer), Node.js and `cloudflared`. If any is missing it asks once (`Y`) and installs it with `winget`.
2. Finds a SQL Server on the PC: the default instance (`.`), `.\SQLEXPRESS` or LocalDB, starting its service if needed. If there is none it offers to install SQL Server 2022 Express. The chosen server is remembered in `%LOCALAPPDATA%\HRHiring\sql-server.txt`; set `HRHIRING_SQL` to force one.
3. Starts the API (Production, reachable only from this PC). The API creates or updates the `HRHiringManagementDB` database by itself.
4. If the database has no Admin yet (a new PC), the first Admin is created from a login generated once on this PC. It is saved in **`ADMIN_LOGIN.txt`** (opened in Notepad, never committed). The Admin chooses a new password at first sign-in. An existing Admin is never changed.
5. Starts the website server (`tools/serve.js`: the web app, `/api` forwarding and the Android app download) and a Cloudflare quick tunnel.
6. Prints the links, saves them in `PUBLIC_LINK.txt`, copies the website link and opens it:
   * **Website:** `https://….trycloudflare.com` (any phone or computer)
   * **Android app:** `https://….trycloudflare.com/HR-Hiring.apk`

Notes:

* The three server windows must stay open. Close them to stop.
* The link changes every time you start. A permanent address needs a Cloudflare account with a domain (named tunnel) or real hosting (`docs/SETUP.md`, section 6).
* Flutter is not needed to run the system: a ready-made web app is in `release/web` and the Android app in `release/HR-Hiring.apk`. The launcher uses a newer local Flutter build (`build/web`) when there is one.
* **Phone app:** on first open it asks for the server. Tap *Connect to server*, paste the website link and tap *Connect*. When the link changes, tap the server button at the top of the sign-in screen and paste the new one.
* The login-token signing key is generated once in `%LOCALAPPDATA%\HRHiring\jwt.key` and never committed.
* **Moving to another PC keeps no accounts or data by itself:** they live in SQL Server, not in this folder. To keep them, back up the database on the old PC and restore it on the new one, and copy `App_Data` (uploaded CVs):

  ```powershell
  sqlcmd -S . -E -Q "BACKUP DATABASE HRHiringManagementDB TO DISK='HRHiring.bak'"
  ```
  ```powershell
  sqlcmd -S . -E -Q "RESTORE DATABASE HRHiringManagementDB FROM DISK='HRHiring.bak'"
  ```
  Without a restore, the new PC starts with an empty database and a new Admin (step 4).

### Updating the ready-made app files

After changing the Flutter app:

```powershell
cd flutter_application_3\flutter_application_3
flutter build web --release --dart-define=API_SAME_ORIGIN=true
flutter build apk --release
```
Then copy `build\web` to `release\web` and `build\app\outputs\flutter-apk\app-release.apk` to `release\HR-Hiring.apk`.

Quick start (development):

```powershell
cd "HRHiringSystemAPI_Following_Your_Style_NET10\HRHiringSystemAPI"
$env:ASPNETCORE_ENVIRONMENT = "Development"
dotnet run --launch-profile HRHiringSystemAPI
```

```powershell
cd "flutter_application_3\flutter_application_3"
flutter run -d chrome --web-port 8080
```
