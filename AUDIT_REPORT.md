# HR HIRING MANAGEMENT SYSTEM: Phase 1 Audit Report

**Date:** 2026-12-05
**Scope:** `HRHiringSystemAPI_Following_Your_Style_NET10/HRHiringSystemAPI` (backend) and `flutter_application_3/flutter_application_3` (Flutter)
**Brand:** The approved "Connection H" identity in `branding/` is preserved unchanged and will be applied in Phase 3.

## How this audit was done

No project file was modified. Every build, analysis and runtime check ran on **copies** in a scratch folder.

| Check | Result |
|---|---|
| Read every source file (backend: 21 files, about 28 KB; Flutter: 19 Dart files, 1,721 lines) | Done |
| `dotnet build` (SDK 11.0.100 targeting `net10.0`, ASP.NET Core 10.0.15 runtime present) | **Succeeds.** 1 obsolete-API warning and **5 NuGet vulnerability warnings** |
| `flutter analyze` | **1 error** and 26 lint infos |
| `flutter test` | **Fails.** The only test does not compile |
| Ran the API against a temporary SQL Server database (`HRHiring_AuditTmp`) and sent 17 real HTTP requests | Done. The database was dropped afterwards |
| Does `HRHiringSystemDB` exist on the default SQL Server instance (`.`)? | **No.** There is no existing data to migrate on this machine. Only the default instance was checked, not `SQLEXPRESS` or `MYSQLSERVER` |

Labels used below: **[VERIFIED]** means reproduced at runtime or by a tool. **[CODE]** means confirmed by reading the code. **[RISK]** means a likely problem that was not reproduced.

---

## 1. Current architecture overview

### Backend: ASP.NET Core Web API (.NET 10)
- Single project, no test project. The code is written in a compressed style with many statements per line (for example, `Program.cs` is 3 lines).
- `Models/Entities.cs` contains 10 entities: `Admin`, `HR`, `Applicant`, `Job`, `Application`, `Interview`, `Evaluation`, `TrainingPlan`, `Notification`, `ActivityLog`.
- `Data/AppDbContext.cs` plus `Data/Configration/EntityConfig.cs` (Fluent API). Configurations exist for 7 of the 10 entities.
- `Repo/IGeneric.cs`, `Repo/Generic.cs`, `Repo/DomainRepos.cs` (`JobRepo`, `ApplicationRepo`). **Only `JobsController` uses a repository.** Every other controller uses `AppDbContext` directly. `ApplicationRepo` is registered but never used.
- `Helper/ProfileMapping.cs`: AutoMapper is used for 4 input mappings only. There are no output DTOs.
- `DTO/Requests.cs`: 10 input DTOs with basic data annotations.
- 10 controllers: `Auth`, `Admin`, `Applicants`, `Applications`, `Jobs`, `Interviews`, plus `Evaluations`, `TrainingPlans`, `Notifications`, `Reports` (all four in `OtherControllers.cs`).
- The database is created with `EnsureCreatedAsync()`. There are no migrations.
- JWT tokens are **issued** by `AuthController`, but **JWT authentication is never configured**.

### Flutter
- Default template project (`flutter_application_3`). Dependencies: `cupertino_icons` only.
- Flat `lib/` with 19 files, each a standalone screen. There is no folder structure, state management, routing, theme, API client, or models.
- Every screen is a **static mock-up with hard-coded data**.

### Overall assessment
Both projects are **early prototypes**. The backend is a thin CRUD foundation with real problems. The Flutter app is a set of disconnected UI mock-ups. **No end-to-end workflow works today.** The real implementation effort is large: most of the system described in your requirements does not exist yet.

---

## 2. Existing features that work

| Feature | Location | Evidence |
|---|---|---|
| Backend compiles and starts on .NET 10 | Whole project | [VERIFIED] |
| SQL Server connection and table creation | `Program.cs` (`EnsureCreated`) | [VERIFIED] Tables were created in the temporary database |
| Admin seeding with a hashed password (ASP.NET `PasswordHasher`) | `Program.cs` | [VERIFIED] Admin login returns a JWT |
| Candidate registration with a hashed password and email uniqueness among candidates | `AuthController.Register` | [VERIFIED] |
| Login for Admin, HR and Applicant, returning a signed JWT with a role claim | `AuthController.Login` | [VERIFIED] With caveats, see section 8 |
| Creating an HR account (as data only, see security problems) | `AdminController.AddHR` | [VERIFIED] |
| Creating a job; rejecting an unknown HR ID | `JobsController.Add` | [VERIFIED] |
| Applying to a job: rejects closed jobs and duplicate applications | `ApplicationsController.Apply` | [VERIFIED] |
| Automatic model validation (400 with ProblemDetails) | `[ApiController]` | [VERIFIED] |
| Unique indexes on email in each user table | `EntityConfig.cs` | [CODE] |
| Score check constraint 0–100 on `Evaluation` | `EntityConfig.cs` | [CODE] |
| Swagger UI in Development | `Program.cs` | [VERIFIED] |
| Flutter screens render visually (login, HR shell, dashboard and others) | `lib/*.dart` | [CODE] Analyzer passes for `lib/` |

---

## 3. Partially implemented features

| Feature | What exists | What is missing |
|---|---|---|
| Authentication | Token issuing, password hashing | Token validation (no `AddAuthentication`/`UseAuthentication`), refresh tokens, logout or revocation, lockout, password reset |
| Admin HR management | List, create and delete HR | Edit, activate or deactivate, authorization; delete crashes (see 5.6) |
| Jobs | Title, description, skills, `IsOpen` | About 15 required fields, Draft/Published/Closed/Cancelled lifecycle, publish and close endpoints, link to approval, search, filter, pagination |
| Applications | Apply, list, update status, delete | Identity taken from the JWT, CV attachment, a defined set of statuses, transition rules, timeline or history, candidate "my applications" |
| Interviews | Create, set result, delete | Interview types and rounds, interviewers, meeting link or location, reschedule or cancel, structured evaluation, candidate view |
| Evaluations | Single score plus comment | Criteria-based scoring, link to an interview, recommendation |
| Training plans | Title, dates, status, linked to an application | Link to a hiring request, trainer, progress, objectives, skills |
| Notifications | Entity and read endpoints | **Nothing ever creates a notification** [CODE]; recipient ownership |
| Activity log | Entity only | **Never written** [CODE] |
| Reports | One summary count endpoint | Filters, real metrics (time to hire, funnel, departments), PDF and Excel export |
| Flutter screens | Visual mock-ups for 17 screens | Data, navigation, actions, validation (see section 6) |

---

## 4. Missing features (do not exist anywhere)

- **Hiring requests and the approval workflow:** HiringRequest, OD review, Training review, final approval, approval history. No entity, endpoint or screen exists.
- **Departments and job categories**, as entities.
- **CV upload, storage and download:** `Application.CVFileName` exists, but there is no upload endpoint, no storage, and no validation.
- **CV parsing and explainable screening:** the Flutter `cv_screening.dart` screen shows hard-coded scores.
- **Configurable recruitment pipeline** per vacancy, **Kanban** view, and **status history**.
- **Candidate profile:** phone, education, skills, experience, certifications, languages, links, completion percentage.
- **Saved jobs**, job search and filter, **job templates**.
- **Interviewer assignment** and interviewer-only access.
- **Email service** (no abstraction and no configuration).
- **Admin features:** system settings, audit-log viewer, HR activation and deactivation.
- **Password reset**, account activation, refresh tokens, logout.
- **Rate limiting**, **CORS** (needed for Flutter web), **global exception handling**, structured error responses.
- **EF Core migrations**, **pagination, sorting and filtering** on all list endpoints.
- **Automated tests:** there is no backend test project, and Flutter has one broken template test.
- **Flutter:** API client, authentication state, secure token storage, routing, role-based navigation, Admin and Candidate dashboards, responsive layouts, theme or design system, branding.

---

## 5. Backend problems

| # | Problem | Location | Evidence |
|---|---|---|---|
| 5.1 | **`GET /api/jobs` returns HTTP 500** whenever a job exists: JSON serializer object cycle (`Job → HR → Jobs → Job…`) | `JobsController.GetAll` → `JobRepo.GetAllAsync` (`Include(HR)`), returning entities directly | [VERIFIED] `JsonException: SerializerCycleDetected` |
| 5.2 | **`GET /api/applications` returns HTTP 500**: same cycle (`Application → Applicant → Applications…`) | `ApplicationsController.GetAll` / `Get` | [VERIFIED] |
| 5.3 | Same pattern, very likely the same crash | `InterviewsController.GetAll` (`Include Application.Applicant`, `Include HR`), `JobsController.Get` | [RISK] |
| 5.4 | Entities returned directly. If the cycle were "fixed" with `ReferenceHandler`, **`PasswordHash` of applicants and HR would be serialized** in responses | `ApplicationsController`, `JobsController`, `InterviewsController` | [CODE] `Applicant`/`HR` include `PasswordHash` |
| 5.5 | **Deleting a candidate who has applications returns 500**: FK `Restrict` violation, with the stack trace returned to the client | `ApplicantsController.Delete` | [VERIFIED] `FK_Applications_Applicants_UserID` |
| 5.6 | **Deleting an HR who owns jobs returns 500** | `AdminController.DeleteHR` | [VERIFIED] |
| 5.7 | Deleting a job with applications returns 500 (same Restrict FK) | `JobsController.Delete` | [RISK] Same mechanism as 5.5 |
| 5.8 | Application status is a free string: `"Banana"` is accepted | `ApplicationsController.UpdateStatus`, `UpdateStatusDTO` | [VERIFIED] 200 OK |
| 5.9 | `ReportsController.Summary` counts `"Accepted"`, but no code ever sets that value; the result depends on whatever strings clients send | `ReportsController` | [CODE] |
| 5.10 | `AdminController.AddHR` always assigns the **first** admin, not the calling admin | `AdminController.AddHR` | [CODE] |
| 5.11 | `ApplicantsController.Update` reuses `RegisterApplicantDTO`, which **requires a password that it then ignores**. Changing the email to an existing one causes a 500 (unique index) instead of 409 | `ApplicantsController.Update` | [CODE] |
| 5.12 | Inconsistent architecture: generic repository used by 1 of 10 controllers; `ApplicationRepo` unused; `Generic<T>` calls `SaveChanges` in every method (no unit of work or transactions) | `Repo/*`, `Program.cs` | [CODE] |
| 5.13 | No global exception handling: unhandled exceptions produce a 500 with a developer page in Development and an empty 500 in Production | `Program.cs` | [VERIFIED] |
| 5.14 | No pagination on any list endpoint | All `GetAll` actions | [CODE] |
| 5.15 | `UseHttpsRedirection` without an HTTPS port logs "Failed to determine the https port" when running on HTTP only | `Program.cs` | [VERIFIED] (log) |
| 5.16 | Obsolete EF Core API `HasCheckConstraint` | `EntityConfig.cs` (EvaluationConfig) | [VERIFIED] Compiler warning CS0618 |
| 5.17 | Compressed code style (whole classes on one line) makes review, diffs and debugging very hard | All `.cs` files | [CODE] |
| 5.18 | Swagger has no JWT "Authorize" support | `Program.cs` | [CODE] |

---

## 6. Flutter problems

| # | Problem | Location | Evidence |
|---|---|---|---|
| 6.1 | **No backend communication at all.** No `http`/`dio` package and no API calls | `pubspec.yaml` | [CODE] |
| 6.2 | **Login does not authenticate.** The button navigates straight to the HR dashboard whatever is typed | `Login_Page.dart:130` | [CODE] |
| 6.3 | **Sidebar navigation does nothing.** Items have no tap handlers, so 15 of 17 screens are **unreachable** from the app | `hr_shell.dart:33-40`, `_item` at `hr_shell.dart:51` | [CODE] |
| 6.4 | Login has no "Create account" link (placeholder comment only); "Forgot password" is an empty handler | `Login_Page.dart:144`, `Login_Page.dart:111` | [CODE] |
| 6.5 | After "creating an account", the candidate is sent to the **HR job-creation screen**, the wrong role | `create_account.dart:69` | [CODE] |
| 6.6 | "Publish Job" shows a **fake success message** without saving anything; the fields are pre-filled with sample text | `jobCreateNew.dart:81`, `jobCreateNew.dart:10-15` | [CODE] |
| 6.7 | "Choose File" only flips a boolean (no file picker, no upload); "Submit Application" then navigates to a static page | `upload_cv.dart:46`, `upload_cv.dart:57` | [CODE] |
| 6.8 | **All dashboard numbers, charts, activity items, tables and candidate names are hard-coded** (for example "486 applicants" and "Mariam Hassan") | `Dashboard_Page.dart:25-28, 57-62, 84-87`, `jobs_management.dart:5`, `applicants.dart:6`, `cv_screening.dart:5`, `evaluations_final.dart:29`, `my_application.dart:29` and others | [CODE] |
| 6.9 | Candidate screens use the **HR sidebar** (`HRShell`), mixing roles | `upload_cv.dart:15`, `job_details.dart`, `my_application.dart`, `notifications.dart` | [CODE] |
| 6.10 | No role-based dashboards: one HR dashboard only, none for Admin or Candidate | — | [CODE] |
| 6.11 | No state management, routing, route guards, session or token storage | `main.dart` | [CODE] |
| 6.12 | No forms or validation (`TextField` without `Form` or validators; password fields not obscured in registration) | `create_account.dart:84`, `jobCreateNew.dart` | [CODE] |
| 6.13 | **Not responsive.** Fixed widths (`width: 500`), fixed paddings (80–90 px) and horizontal `Row`s will overflow on phones | `Login_Page.dart`, `create_account.dart`, `upload_cv.dart`, `Dashboard_Page.dart` | [RISK] Not run on a device |
| 6.14 | **Accessibility:** font sizes of 7–9 px are common (labels, nav, statuses) | `hr_shell.dart:61` (9 px), `evaluations_final.dart:46` (8 px), `my_application.dart:41` (7 px) and others | [CODE] |
| 6.15 | No theme or design system: colors are duplicated with slight variations (`0xff324a7e` vs `0xFF2E4A8A`, `0xff111827` vs `0xFF0F172A`), and there is no logo | All screens, `main.dart` | [CODE] |
| 6.16 | No loading, empty, error or permission-denied states anywhere | All screens | [CODE] |
| 6.17 | **`flutter analyze` reports an error and `flutter test` fails to compile**: the test references `MyApp`, which does not exist | `test/widget_test.dart:16` | [VERIFIED] |
| 6.18 | 26 lint infos: non-standard file names (`Login_Page.dart`, `Dashboard_Page.dart`, `jobCreateNew.dart`), missing `key` parameters, and others | Various | [VERIFIED] |
| 6.19 | App identity is still the template (`flutter_application_3`, description "A new Flutter project.") | `pubspec.yaml` | [CODE] |

---

## 7. Database problems

| # | Problem | Location | Evidence |
|---|---|---|---|
| 7.1 | `EnsureCreated` and **no migrations**, so the schema cannot be evolved safely | `Program.cs` | [CODE] |
| 7.2 | **Three separate user tables** (`Admins`, `HRs`, `Applicants`) with **overlapping integer IDs**. Admin #1, HR #1 and Applicant #1 all get the claim `UserId=1`. Once authorization is added, an ID alone cannot identify a user | `Entities.cs`, `AuthController.CreateToken` | [VERIFIED] Token shows `UserId` without table context |
| 7.3 | Email is unique **per table only**. The same email can exist as a candidate **and** an admin or HR, which creates login ambiguity | `EntityConfig.cs`, `AuthController.Register` | [VERIFIED] See 8.6 |
| 7.4 | `Notification.UserID` has no foreign key and cannot know which user table it refers to | `Entities.cs` | [CODE] |
| 7.5 | `TrainingPlan`, `Notification`, `ActivityLog` have no Fluent configuration: lengths default to `nvarchar(max)` and there are no indexes | `EntityConfig.cs` | [CODE] |
| 7.6 | Missing core indexes: `Applications(UserID, JobID)` should be **unique** (duplicate prevention currently only happens in code, so concurrent requests can create duplicates), `Applications.Status`, `Jobs.IsOpen`, `Notifications(UserID, IsRead)` | `EntityConfig.cs` | [CODE] / [RISK] Race condition |
| 7.7 | Inconsistent delete behaviors: `Application` uses **Restrict** to Applicant and Job (causes the 500s in section 5), while `Interview`, `Evaluation`, `TrainingPlan` **cascade** from `Application`. Deleting an application silently deletes its interviews and evaluations, which loses the audit history | `EntityConfig.cs` | [VERIFIED] (Restrict) / [CODE] (Cascade) |
| 7.8 | No soft-delete or archive columns, no `CreatedAt`/`UpdatedAt` on most tables, no `IsActive` on users | `Entities.cs` | [CODE] |
| 7.9 | No `rowversion` concurrency tokens on workflow entities (approvals, status changes) | — | [RISK] |
| 7.10 | Missing domain tables: Department, JobCategory, HiringRequest, HiringApproval, ApplicationStatusHistory, CV/Document, ScreeningResult, InterviewEvaluation/Criteria, RefreshToken, SavedJob, Candidate profile details | — | [CODE] |

---

## 8. Security problems

| # | Severity | Problem | Location | Evidence |
|---|---|---|---|---|
| 8.1 | **Critical** | **No authentication middleware and no `[Authorize]` anywhere.** Every endpoint is public | `Program.cs` (no `AddAuthentication`/`UseAuthentication`/`UseAuthorization`), all controllers | [VERIFIED] |
| 8.2 | **Critical** | **Anyone can create HR accounts anonymously and then log in as HR** | `POST /api/admin/hrs` | [VERIFIED] Created "rogue@x.com" anonymously, then got an HR token |
| 8.3 | **Critical** | A garbage bearer token is accepted (tokens are never validated) | All endpoints | [VERIFIED] `Authorization: Bearer garbage` returned 200 on `/api/admin/dashboard` |
| 8.4 | **Critical** | **IDOR everywhere.** Apply as any `UserID`, read anyone's notifications, edit or delete any candidate, change any application status, delete jobs, interviews and HR accounts | `ApplicationsController.Apply` (client `UserID`), `NotificationsController.Get(userId)`, `ApplicantsController`, others | [VERIFIED] (apply, status, notifications, delete) |
| 8.5 | **High** | Client supplies `HRID` for jobs, interviews and evaluations, so actions can be attributed to any HR | `AddJobDTO`, `AddInterviewDTO`, `AddEvaluationDTO` | [VERIFIED] (job creation) |
| 8.6 | **High** | **Account shadowing.** A candidate can register with an existing Admin or HR email. Login checks the `Applicants` table first, so when the passwords match, the person receives a **candidate** token for the admin's email. A typo'd email from a phishing setup can lock or hijack identity resolution | `AuthController.Register` and `Login` order | [VERIFIED] Registered `admin@hrhiring.com` as candidate; login returned `role: Applicant` |
| 8.7 | **High** | **Hard-coded default admin credentials** (`admin@hrhiring.com` / `Admin@123`), seeded automatically and published in the README | `Program.cs`, `README.md` | [CODE] |
| 8.8 | **High** | **JWT signing key committed** in `appsettings.json` | `appsettings.json` | [CODE] |
| 8.9 | **High** | **Vulnerable packages:** `AutoMapper 12.0.1` (3 high-severity advisories) and transitive `System.Security.Cryptography.Pkcs 9.0.4` (1 high, 1 moderate) | `HRHiringSystemAPI.csproj` | [VERIFIED] NuGet audit NU1902/NU1903 |
| 8.10 | Medium | No login rate limiting, lockout or brute-force protection; 5-hour access tokens with no revocation | `AuthController.Login` | [CODE] |
| 8.11 | Medium | Password policy is a minimum of 6 characters only | `RegisterApplicantDTO`, `AddHRDTO` | [CODE] |
| 8.12 | Medium | Stack traces and SQL details are returned to clients in Development; there is no safe error contract | `Program.cs` | [VERIFIED] |
| 8.13 | Medium | Entities serialized directly risk leaking `PasswordHash` (see 5.4) | Controllers | [CODE] |
| 8.14 | Medium | No CORS policy (Flutter web is blocked) and `AllowedHosts: *` | `Program.cs`, `appsettings.json` | [CODE] |
| 8.15 | Info | Login timing differs depending on which table matched (user enumeration) | `AuthController.Login` | [RISK] |
| 8.16 | Info | No audit trail: `ActivityLog` is never written | — | [CODE] |

---

## 9. Integration problems

| # | Problem | Evidence |
|---|---|---|
| 9.1 | **Zero integration.** The Flutter app makes no network calls | [CODE] |
| 9.2 | No API base-URL configuration, which matters per platform (Android emulator `10.0.2.2`, web, desktop) | [CODE] |
| 9.3 | No CORS, so Flutter web cannot call the API | [CODE] |
| 9.4 | The login response contains only `token` (no role, name, or expiry), so the client must decode the JWT to route | [VERIFIED] |
| 9.5 | Response shapes are inconsistent: anonymous objects, raw entities, plain strings (`"Already applied"`), ProblemDetails | [VERIFIED] |
| 9.6 | Field contract mismatches: the Flutter job form has Department, Certificates, Experience; the API `Job` has only Title, Description, Skills. Registration collects Phone; the API has no phone field | [CODE] |
| 9.7 | No multipart CV upload endpoint for Flutter to call | [CODE] |

---

## 10. Recommended improvements and decisions

These are design decisions that change the plan. Each has a recommendation.

| # | Decision | Recommendation | Why |
|---|---|---|---|
| D1 | **Identity model** | Replace the 3 user tables with **ASP.NET Core Identity** (`IdentityUser<int>`) using the roles Admin, HR and Candidate, plus a `CandidateProfile` table and an HR profile. | Fixes 7.2, 7.3 and 8.6 at the root, and provides lockout, password-reset tokens, security stamps and normalized emails without custom crypto. Safe now because **no production database exists on this machine** (please confirm none exists elsewhere). |
| D2 | **OD and Training reviewers** | No new roles. Use **permissions assigned to HR users** (`HiringRequests.ReviewOD`, `HiringRequests.ReviewTraining`, `HiringRequests.FinalApprove`, `Interviews.Evaluate`), checked by authorization policies. Approval stages are configurable as rows. | Matches your "avoid unnecessary roles" rule. |
| D3 | **AutoMapper** (vulnerable 12.0.1) | Upgrade to a patched AutoMapper version (exact version to be confirmed against the advisories at upgrade time; v15+ uses a commercial or community license), **or** remove it in favour of explicit projection mapping. My recommendation: **explicit mapping**, because it means fewer dependencies, no licensing question, and LINQ projections that also prevent over-fetching. | Your stack list names AutoMapper, so this is your call. |
| D4 | **Repository pattern** | Keep `IGeneric<T>`/`Generic<T>`, but remove `SaveChanges` from it and add a **Unit of Work**. Business logic moves to **services** (`HiringRequestService`, `ApplicationService` and others). Controllers become thin. | Preserves your existing style and adds transactions. |
| D5 | **CV parsing** | Rule-based, **explainable** extraction and matching: **PdfPig** (Apache-2.0) for PDF and **DocumentFormat.OpenXml** (MIT) for DOCX, plus a skills and synonyms dictionary, with weighted criteria (skills, experience, education, certifications). Add an `ICvAnalysisService` abstraction so an LLM provider can be plugged in later. AI never auto-rejects. | Real, testable, no external credentials needed. |
| D6 | **Reports export** | **ClosedXML** (MIT) for Excel and **QuestPDF** for PDF (Community license, free under USD 1M annual revenue; please confirm this fits). | — |
| D7 | **Email** | `IEmailSender` with SMTP configured from settings or user secrets, plus an `EmailLog` table. Without credentials, emails are logged as **"Not sent – no provider configured"**, never as "sent". | Honest delivery status. |
| D8 | **Flutter packages** | `flutter_riverpod` (state), `go_router` (routing and role guards), `dio` (API client and refresh interceptor), `flutter_secure_storage` (tokens), `file_picker` (CV), `fl_chart` (charts), `flutter_svg` (logo), fonts bundled as assets (Plus Jakarta Sans and Inter, OFL). | Mature, widely used, minimal set. |
| D9 | **Flutter structure** | Feature-first: `lib/core` (api, auth, theme, router, widgets), `lib/features/<feature>/{data,presentation}`. Existing screens are **moved and reused** as the visual starting point, not discarded. | — |
| D10 | **Target platforms** | Primary: **Windows desktop and Web** (wide layouts with sidebar) plus **Android** (adaptive navigation). iOS and macOS kept buildable but not tested (no Mac available). | Please confirm. |
| D11 | **Code style** | Reformat the backend to standard one-statement-per-line C# as files are touched. | Needed for maintainability; behaviour unchanged. |

### UI/UX direction (concise; the full plan goes for your review before Phase 3)
- **Design tokens** from the approved brand: Navy `#0A1F44`, Electric Blue `#1E6BFF`, Talent Teal `#14C8A8`, neutrals and status colors as approved; an 8-pt spacing scale; radii of 8, 12 and 16; 2 elevation levels; a single outlined icon set (Material Symbols Rounded).
- **Typography:** Plus Jakarta Sans for headings and Inter for UI text, with a **14 px minimum body size** (fixes 6.14).
- **Shells:** navy sidebar with the logo for Admin and HR on wide screens, collapsing to a navigation rail and then a bottom navigation bar; a top-nav candidate portal (job-board feel).
- **Key screens:** role dashboards with KPI cards, funnel and activity; data tables with search, filter, sort and pagination; **Kanban pipeline**; hiring-request approval stepper; screening report with explanation bars; interview scheduler with evaluation form; candidate job search with application timeline.
- **Shared state widgets:** loading skeletons and empty, error, offline and permission-denied states.

---

## 11. Prioritized implementation roadmap

Each phase ends with `dotnet build`, `dotnet test`, `flutter analyze` and `flutter test`, and actual results are reported. Approval gates are marked with 🔒.

### Phase 1: Architecture and database 🔒 (plan presented for approval before coding)
1. Final entity model and ER diagram (Identity users and roles or permissions, Department, JobCategory, HiringRequest, HiringApproval and ApprovalStage, Job (extended), JobTemplate, SavedJob, CandidateProfile and sub-tables, CvDocument, ScreeningResult, Application, ApplicationStatusHistory, PipelineStage, Interview, InterviewInterviewer, InterviewEvaluation and criteria scores, TrainingPlan and progress, Notification, EmailLog, ActivityLog, RefreshToken).
2. Delete behaviours (Restrict and soft-delete for history-bearing data), indexes, unique constraints, concurrency tokens.
3. Replace `EnsureCreated` with an **initial migration** and a safe seeder (admin created from configuration or user secrets, forced password change).

### Phase 2: Backend (most critical items first)
1. **P0 security:** JWT validation, correct middleware order, `[Authorize]` and policies on every controller, identity from claims only, removal of client-supplied `UserID`/`HRID`, secrets moved to user secrets or environment variables, vulnerable packages fixed, rate limiting on authentication, CORS.
2. **P0 stability:** output DTOs everywhere (fixes the 500s and hash leakage), global exception handler with ProblemDetails, unit of work and services, pagination, filtering and sorting.
3. Authentication: refresh tokens with rotation, logout and revocation, password reset (token logged or emailed), Admin HR lifecycle (create, edit, deactivate, reactivate, delete with rules).
4. Hiring request workflow: OD, Training and Final approval with history; publishing blocked until approved.
5. Jobs: full fields, lifecycle, templates, search and filter, auto-close on deadline.
6. Candidate profile and secure CV storage (outside web root, validated by extension, size **and magic bytes**, random file names, authorized download stream).
7. Applications: configurable pipeline, validated transitions, timeline, withdrawal, notifications.
8. CV screening service (explainable scores, HR-editable extraction, history).
9. Interviews: rounds, interviewers, reschedule and cancel, criteria-based evaluation, interviewer-only access.
10. Training plans; notifications and email service; activity or audit log.
11. Dashboards (Admin, HR, Candidate) and reports with filters, PDF and Excel export.
12. **Test project** (xUnit, `WebApplicationFactory` with a SQL Server test database): auth, authorization or IDOR, workflow, validation, upload, reports-vs-database.

### Phase 3: Flutter 🔒 (detailed UI/UX plan with key screen layouts presented first)
1. Restructure, theme and design system, branding (logo, app icon, fonts), fix the analyzer error and broken test.
2. API client, auth state, secure storage, auto-refresh, go_router role guards.
3. Rebuild each existing screen on top of the design system and wire it to real data; add the missing screens (Admin area, hiring requests, approvals, Kanban, profile, saved jobs, notifications, reports).
4. Responsive layouts and all UX states.

### Phase 4: Integration
End-to-end verification of every workflow from Flutter through the API to SQL Server, including error scenarios and session expiry.

### Phase 5: Testing and fixes
The full scenario list from your brief (Admin creates HR → … → candidate receives decision), plus negative and IDOR tests, a security review and a UI review.

### Phase 6: Delivery
Architecture docs, schema, API reference, setup (SQL Server, migrations, secrets), run instructions, test results, known limitations.

### Honest effort note
This is a **near-complete build** on top of a thin foundation, not a polish job. I will work phase by phase and report real build and test output at each gate. Features I cannot verify on this machine (for example iOS builds and real email delivery without SMTP credentials) will be reported as unverified.
