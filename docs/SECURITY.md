# Security model

**The backend is the only authority.** The Flutter app hides screens a user cannot use. That is convenience, not protection. Every rule below is enforced by the API on every request, and the test suite calls the API directly to prove it (`HRHiringSystemAPI.Tests/AuthorizationTests.cs`).

## Accounts and roles

| Role | How the account is created | Notes |
|---|---|---|
| Admin | Seeded once from `Seed:AdminEmail` / `Seed:AdminPassword` (configuration, never code) | Must change the password at first sign-in. The seed never promotes an existing account. |
| HR | Created only by an Admin (`POST /api/admin/hr-users`) | There is no public HR registration. Gets a temporary password that must be changed at first sign-in. |
| Candidate | Self-registration (`POST /api/auth/register`) | Registration always creates a Candidate. The role cannot be chosen by the client. |

OD review, Training review and Final approval are **permissions** (`permission` claims) on HR accounts, not separate account types. Each approval stage names the permission it needs, and the API checks it when a review is submitted.

**Account takeover protection.** Emails are unique (Identity `RequireUniqueEmail`, normalised). Registering with an email that already belongs to any account (Admin, HR or Candidate, active or deactivated) returns `409 email_taken` and changes nothing. Tested in `AuthTests`.

## Authentication

* Passwords: at least 8 characters with upper case, lower case and a digit (ASP.NET Core Identity hashing). Five failed sign-ins lock the account for 15 minutes.
* Access token: JWT signed with HMAC-SHA256, 15 minutes, carrying `sub`, `role`, `permission`, `sstamp` (security stamp) and `jti`.
* **Revocation:** on every request the API compares the token's security stamp with the database and checks that the user is active and not deleted. Changing or resetting a password, deactivating, deleting, changing permissions, or "sign out everywhere" rotates the stamp, so existing access tokens stop working immediately (not after 15 minutes).
* Refresh token: random 64 bytes, stored **hashed** (SHA-256), 7 days, rotated on every use. Reusing an already-rotated token revokes the whole token family (theft detection).
* A user flagged "must change password" can call only the auth endpoints until they change it (`403 password_change_required`).
* Password reset: `forgot-password` always returns the same response, whether or not the email exists (no account enumeration). The reset link uses an Identity token, and a successful reset revokes all sessions.

## Authorization

* A fallback policy requires an authenticated user everywhere. Only the job board, vacancy details, department list, health check and the sign-in/registration/reset endpoints are anonymous.
* Role checks on controllers (`Admin`, `HR`, `HR or Admin`, `Candidate`).
* **Ownership (IDOR) checks in services:** candidates can only read and change their own profile, CVs, applications, interviews, offers and notifications. Other IDs return `404`, so the API does not even confirm they exist. Tested for each resource.
* Candidates never receive internal data: no screening scores, HR notes, interviewer names or scorecards. The candidate DTOs simply do not contain those fields.

## Files (CVs)

* Only `.pdf` and `.docx`, at most 5 MB (`Storage:MaxCvBytes`), with a 6 MB request cap.
* The content is checked against the extension (PDF signature; DOCX must be a real Word document). Macro-enabled documents are rejected even when renamed.
* Files are stored under a random name in a private folder outside the web root and served only through `GET /api/cvs/{id}/download`, which checks ownership or an HR/Admin role. File names are sanitised.
* Text extraction runs in-process with PdfPig and OpenXML. Nothing is executed.

## Screening

Screening is rule-based and explainable (skills, experience, education, certifications, with weights set by the Admin). It **never** rejects or moves a candidate. Every stage change is made by a person and recorded in the history.

## Transport and browser hardening

* Rate limiting per IP (auth, uploads, global), configurable.
* CORS: explicit origins from configuration. Development also allows `localhost` origins.
* Security headers: `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, `Permissions-Policy`, and a restrictive `Content-Security-Policy` on API responses (Swagger excluded).
* Errors are ProblemDetails with a stable `code`. Unhandled exceptions return a generic message, and details are logged server-side only.
* HTTPS: set `UseHttpsRedirection=true` and terminate TLS in production. Android allows cleartext HTTP only to `10.0.2.2`, `localhost` and `127.0.0.1`. iOS allows only local networking (`NSAllowsLocalNetworking`).
* Report exports guard against spreadsheet formula injection (cells that start with `=`, `+`, `-` or `@` are escaped).

## Audit

Security and data-changing actions (sign-ins and failed sign-ins, refresh-token reuse, password changes and resets, HR account changes, hiring-request and approval actions, stage changes, offers, interviews, CV uploads and downloads, profile views and report generation) are written to `AuditLogs` with the user, IP, entity and details. The app has no endpoint that edits or deletes audit entries.

## Token storage in the app (and the web trade-off)

* The access token is kept **in memory only**.
* The refresh token is stored with `flutter_secure_storage`: Keychain on iOS and Keystore-backed encrypted storage on Android.
* **Web:** browsers have no hardware-backed secret store. `flutter_secure_storage` encrypts the value with WebCrypto, but it still lives in `localStorage`, where script injected into the page (XSS) could read it. Mitigations: the access token is never persisted, the refresh token is rotated on every use with reuse detection, it expires after 7 days, and "sign out everywhere" revokes it. A stricter alternative for a production web deployment is an HttpOnly, Secure, SameSite cookie for the refresh token. That needs the API and the web app on the same site, so it is not enabled by default.

## Secrets

* No production secret is in the repository. `appsettings.json` has empty `Jwt:Key`, `Seed:*` and `Email:*` values.
* Development secrets on this machine are in .NET user-secrets (outside the repository).
* Outside Development and Testing the API refuses to start without `Jwt:Key`.

## Email honesty

Each email is recorded in `EmailLogs` with a status:

* `NotConfigured`: no SMTP server is configured, so nothing was sent.
* `Pending`: queued.
* `AcceptedByProvider`: the SMTP server accepted the message. **This is not proof of delivery to the inbox.**
* `Failed`: the attempt failed. The error is kept.

The Admin dashboard shows these states with the same wording.
