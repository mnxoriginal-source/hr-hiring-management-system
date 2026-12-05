# Setup, configuration, run and build

Two projects live in this folder:

| Folder | What it is |
|---|---|
| `HRHiringSystemAPI_Following_Your_Style_NET10/HRHiringSystemAPI` | ASP.NET Core (.NET 10) Web API with Identity, EF Core and SQL Server |
| `HRHiringSystemAPI_Following_Your_Style_NET10/HRHiringSystemAPI.Tests` | Backend integration and unit tests (xunit v3) |
| `flutter_application_3/flutter_application_3` | Flutter client for Android, iOS and Web |
| `branding/` | The approved logo files. They are the source of truth: do not edit them |
| `_original_backup/` | Archive of the original Flutter files that were replaced |

## Prerequisites

* .NET SDK 10 (tested with the SDK on this machine; `global.json` selects the Microsoft.Testing.Platform runner).
* SQL Server reachable from the API (tested against a local default instance, `Data Source=.`, Windows authentication).
* Flutter 3.44 or later (tested with 3.44.6) for the client.
* Android: Android SDK with accepted licenses (`flutter doctor --android-licenses`).
* iOS: a Mac with Xcode and CocoaPods. iOS cannot be built on Windows.

## 1. Configure the API

Settings come from `appsettings.json`, then `appsettings.{Environment}.json`, then user-secrets (Development only), then environment variables (`Section__Key`). **No secret is committed to the repository.**

| Setting | Required | Notes |
|---|---|---|
| `ConnectionStrings:DefaultConnection` | yes | Default: database `HRHiringManagementDB` on `.` |
| `Jwt:Key` | yes outside Development/Testing | At least 32 bytes of random data. In Development and Testing an ephemeral random key is generated if none is set (tokens then stop working after a restart). In any other environment the API refuses to start without it. |
| `Jwt:AccessTokenMinutes` / `Jwt:RefreshTokenDays` | no | 15 minutes / 7 days |
| `Seed:AdminEmail`, `Seed:AdminPassword` | first run only | Creates the first Admin if no account with that email exists. The admin must change the password at first sign-in. An existing account is never promoted. |
| `Storage:Root`, `Storage:MaxCvBytes` | no | Private folder for CV files (outside `wwwroot`), 5 MB limit |
| `Email:Host` … `Email:FromAddress` | no | Without `Email:Host`, emails are recorded with status `NotConfigured` and are **not sent**. |
| `Frontend:BaseUrl` | yes for emails | Used to build password-reset and notification links |
| `Cors:AllowedOrigins` | yes outside Development | List of web origins allowed to call the API. Development also allows any `localhost` origin. |
| `RateLimiting:*` | no | Per-IP limits per minute: auth endpoints, CV uploads and everything else |
| `UseHttpsRedirection` | production: `true` | Put the API behind HTTPS in production |
| `Database:ApplyMigrationsOnStartup` | no | `true` applies pending migrations at startup. Migrations never drop the database. |

Development secrets (run from the API folder):

```powershell
dotnet user-secrets set "Jwt:Key" "<at least 32 random bytes, base64>"
```

```powershell
dotnet user-secrets set "Seed:AdminEmail" "admin@your-domain"
```

```powershell
dotnet user-secrets set "Seed:AdminPassword" "<a strong temporary password>"
```

Optional SMTP (for real email):

```powershell
dotnet user-secrets set "Email:Host" "smtp.your-provider.example"
```

(also `Email:Username`, `Email:Password`, `Email:Port`, `Email:FromAddress`).

## 2. Run the API

```powershell
cd "D:\HR HIRING MANAGEMENT SYSTEM\HRHiringSystemAPI_Following_Your_Style_NET10\HRHiringSystemAPI"
$env:ASPNETCORE_ENVIRONMENT = "Development"
dotnet run --launch-profile HRHiringSystemAPI
```

* HTTP: `http://localhost:5188`, HTTPS: `https://localhost:7188`
* Swagger UI (Development only): `/swagger`
* Health check: `/health` (returns `Healthy` when the database is reachable)

Database migrations are in `Data/Migrations`. To apply them by hand instead of at startup:

```powershell
dotnet tool restore
```

```powershell
dotnet ef database update
```

## 3. Run the Flutter app

The API address is set at build time with `--dart-define=API_BASE_URL=...`. Defaults:

* Android emulator: `http://10.0.2.2:5188` (the emulator's alias for the host computer)
* Everything else: `http://localhost:5188`

```powershell
cd "D:\HR HIRING MANAGEMENT SYSTEM\flutter_application_3\flutter_application_3"
flutter pub get
```

Web (development):

```powershell
flutter run -d chrome --web-port 8080
```

Android emulator:

```powershell
flutter run -d emulator-5554
```

A physical phone needs the computer's LAN address and the API listening on it, for example `--dart-define=API_BASE_URL=http://192.168.1.20:5188`. Cleartext HTTP is allowed only for `10.0.2.2`, `localhost` and `127.0.0.1` (see `android/app/src/main/res/xml/network_security_config.xml`), so any other host must use HTTPS.

## 4. Build for release

Web:

```powershell
flutter build web --release --dart-define=API_BASE_URL=https://api.your-domain
```

Serve `build/web` from any static host and add its origin to `Cors:AllowedOrigins`.

Android (needs the Android SDK and a signing key configured in `android/app/build.gradle.kts`; the project currently signs release builds with the debug key, as generated by Flutter). `android/gradle.properties` sets `kotlin.incremental=false` because Kotlin incremental caches fail when the project and the pub cache are on different drives:

```powershell
flutter build apk --release --dart-define=API_BASE_URL=https://api.your-domain
```

iOS (on a Mac with Xcode):

```bash
cd flutter_application_3/flutter_application_3
flutter pub get
cd ios && pod install && cd ..
flutter build ipa --release --dart-define=API_BASE_URL=https://api.your-domain
```

Before an App Store build: set a bundle identifier and team in Xcode (`Runner` target), keep `NSAllowsLocalNetworking` only if you need local testing, and review the app icon set (generated from the approved logo).

## 5. Run the tests

Backend (creates and then drops a throwaway database named `HRHiring_Tests_<guid>`; it never touches `HRHiringManagementDB`):

```powershell
cd "D:\HR HIRING MANAGEMENT SYSTEM\HRHiringSystemAPI_Following_Your_Style_NET10"
dotnet test
```

Flutter:

```powershell
cd "D:\HR HIRING MANAGEMENT SYSTEM\flutter_application_3\flutter_application_3"
flutter test
```

See `docs/TESTING.md` for what each suite covers.

## 6. Deploy (instructions only; nothing has been deployed)

No hosting credentials were available, so the system has **not** been deployed anywhere. To deploy it:

1. **Database.** Create an empty SQL Server database and a login with rights on it only. Apply the migrations from a machine that can reach it, either with `dotnet ef database update --connection "<connection string>"` or by setting `Database:ApplyMigrationsOnStartup=true` for the first start.
2. **API.** Publish it:

   ```powershell
   cd "HRHiringSystemAPI_Following_Your_Style_NET10\HRHiringSystemAPI"
   dotnet publish -c Release -o .\publish
   ```

   Host `publish` on IIS, Azure App Service, a Linux service behind nginx, or a container. Set `ASPNETCORE_ENVIRONMENT=Production` and provide the settings in section 1 as environment variables (for example `ConnectionStrings__DefaultConnection`, `Jwt__Key`, `Cors__AllowedOrigins__0`, `Frontend__BaseUrl`, `Email__Host`), never in a committed file. Serve it only over HTTPS and set `UseHttpsRedirection=true`.
3. **CV storage.** Point `Storage:Root` at a private, backed-up folder that the web server does not serve.
4. **Web client.** `flutter build web --release --dart-define=API_BASE_URL=https://<api host>`, upload `build/web` to a static host, configure it to serve `index.html` for unknown paths, and add the site's origin to `Cors:AllowedOrigins`.
5. **First admin.** Set `Seed:AdminEmail` and a strong temporary `Seed:AdminPassword` for the first start, sign in, change the password, then remove `Seed:AdminPassword` from the configuration.
6. **Email.** Configure `Email:*` with a real SMTP provider and check on the Admin dashboard that messages move to "Accepted by the mail server". That status means the provider accepted the message, not that it reached an inbox.
