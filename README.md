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

Double-click **`START_HR_HIRING.cmd`**. It opens three windows: the API (Production mode, reachable only from this PC), the website server (`tools/serve.js`, which also forwards `/api` to the API), and a Cloudflare quick tunnel. The launcher prints the public `https://….trycloudflare.com` link, copies it to the clipboard, saves it in `PUBLIC_LINK.txt` and opens it.

* Anyone, on a phone or a computer, can use the system from that link while the three windows stay open. Close them to stop.
* The link changes every time you start. A permanent address needs a Cloudflare account with a domain (named tunnel) or real hosting (`docs/SETUP.md`, section 6).
* Needs on this PC: .NET 10 SDK, SQL Server, Node.js, `cloudflared`, and Flutter only if `build/web` is missing.
* The login-token signing key is generated once in `%LOCALAPPDATA%\HRHiring\jwt.key` and never committed.
* The Android APK has a fixed server address, so phones should use the public link in the browser. The web app is fully responsive.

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
