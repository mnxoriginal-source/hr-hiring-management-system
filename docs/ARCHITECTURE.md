# Architecture

```
 Flutter app (Android / iOS / Web)                 ASP.NET Core API (.NET 10)                 SQL Server
 ┌───────────────────────────────┐   HTTPS/JSON   ┌──────────────────────────────────┐   EF Core   ┌──────────────────┐
 │ GoRouter (role-aware screens) │ ─────────────▶ │ Middleware: rate limit, CORS,    │ ──────────▶ │ HRHiringManage-  │
 │ Riverpod providers            │   Bearer JWT   │ security headers, JWT + stamp    │             │ mentDB           │
 │ Dio ApiClient (refresh/retry) │ ◀───────────── │ check, forced password change    │             └──────────────────┘
 │ flutter_secure_storage        │  ProblemDetails│ Controllers → Services → DbContext│
 └───────────────────────────────┘                │ Background: EmailDispatcher (SMTP)│ ──▶ SMTP server (optional)
                                                  │ Private file store: App_Data/     │
                                                  └──────────────────────────────────┘
```

## Backend

* **Layers:** thin controllers in `Controllers/`, business rules in `Services/`, EF Core entities in `Models/`, request and response DTOs in `DTO/`. Entities are mapped to DTOs explicitly (no AutoMapper); entities are never returned.
* **Identity:** `AppUser : IdentityUser<int>` with roles Admin, HR and Candidate. Approval rights are `permission` claims.
* **Errors:** services throw `ApiException` (`NotFound`, `Forbidden`, `Conflict`, `Validation`). A global handler turns them into ProblemDetails with a `code`.
* **Transactions:** multi-step changes (submitting an application, reviews, offers, stage changes) run in explicit transactions.
* **Notifications:** `NotificationService` writes the in-app notification and an `EmailLog` row in the same transaction. `EmailDispatcher` (a hosted service) sends pending emails with MailKit when SMTP is configured and records an honest status (see SECURITY.md).
* **Reports:** one `ReportDto` per report type feeds the on-screen table, the Excel export (ClosedXML) and the PDF export (PDFsharp-MigraDoc 6.2.4, MIT).
* **CV parsing:** `CvParsing` extracts text (PdfPig for PDF, OpenXML for DOCX) and finds skills, education, experience years, certifications, languages, contacts and links with transparent rules. HR can correct the parsed data (`PUT /api/cvs/{id}/parsed`).
* **Screening:** `ScreeningEngine` scores skills, experience, education and certifications against the vacancy, using weights from `SystemSettings`. Each criterion stores a written explanation. Results are advisory only.

### Workflow rules

* **Hiring request:** Draft → submit → each active approval stage in order (default OD → TRAINING → FINAL). A reviewer can approve, request changes (back to the requester) or reject. The Training stage can attach training requirements. After final approval, vacancies can be opened, up to the approved headcount.
* **Vacancy:** Draft → Published ⇄ Unpublished → Closed → Archived. A vacancy closes automatically when every opening is filled. Each vacancy can turn optional pipeline stages off. Applied, Hired, Rejected and Withdrawn are always kept.
* **Application:** moves only along allowed transitions. Rejecting needs a reason, and moving back needs a note. The Offer stage is reached only by sending an offer, and Hired only after the offer is accepted (when the vacancy uses the Offer stage). Only the candidate can withdraw. Every move is written to the stage history.
* **Interview:** scheduled with one or more HR interviewers, then rescheduled, cancelled (with a reason) or completed. Only assigned interviewers submit scorecards (five 1–5 scores plus a recommendation).
* **Training plan:** Planned → In progress → Completed or Cancelled. A plan cannot be completed while items are still open.

## Database

`Data/AppDbContext.cs`. Enums are stored as strings. Delete behaviour is restrictive by default, so history is not lost by cascade. Migration: `Data/Migrations/*_InitialCreate`.

| Area | Tables |
|---|---|
| Identity | `AspNetUsers` (with FullName, IsActive, IsDeleted, MustChangePassword, DepartmentId, …), `AspNetRoles`, `AspNetUserRoles`, `AspNetUserClaims` (permissions), `RefreshTokens` |
| Organisation | `Departments`, `ApprovalStages`, `SystemSettings` (screening weights) |
| Hiring requests | `HiringRequests`, `HiringRequestSkills`, `HiringApprovals`, `TrainingRequirements` |
| Vacancies | `Jobs` (PipelineStages as CSV), `JobSkills`, `SavedJobs` |
| Candidates | `CandidateProfiles`, `CandidateSkills`, `CandidateEducations`, `CandidateExperiences`, `CandidateCertifications`, `CandidateLanguages`, `CvDocuments` |
| Recruitment | `Applications` (unique per candidate and vacancy), `ApplicationStageHistory`, `ScreeningResults`, `Offers`, `Interviews`, `InterviewInterviewers`, `InterviewEvaluations` |
| Training | `TrainingPrograms`, `TrainingPlans`, `TrainingPlanItems` |
| Messaging and audit | `Notifications`, `EmailLogs`, `AuditLogs` |

## Flutter app

```
lib/
  main.dart                     MaterialApp.router, themes, localization delegates
  core/config/app_config.dart   API_BASE_URL (dart-define) and timeouts
  core/network/                 ApiClient (Dio, in-memory access token, single-flight refresh), ApiException
  core/storage/                 TokenStorage (refresh token only, secure storage)
  core/router/app_router.dart   Route tree + guard() (role-aware navigation, forced password change)
  core/theme/                   Brand colours and light/dark themes (Plus Jakarta Sans and Inter)
  core/widgets/                 App shell (navy sidebar or drawer), brand mark, charts, form helpers, shared UI
  features/auth/                Session controller, sign-in, registration, password flows
  features/public/              Job board and vacancy details, apply dialog
  features/candidate/           Dashboard, applications with progress, interviews, profile and CVs, saved jobs, training
  features/hr/                  Dashboard, hiring requests and approvals, vacancies and pipeline board, applicants,
                                screening explanation, interviews and scorecards, training, reports
  features/admin/               Overview, HR accounts and permissions, departments, settings, audit log
  features/notifications/       In-app notification list and panel
  l10n/                         ARB files (English, Arabic) and generated AppLocalizations
  models/                       Thin typed wrappers over the API JSON
```

* **State:** Riverpod `FutureProvider`s per screen (auto-disposed, keyed by filters). Each mutation invalidates the providers it affects.
* **Layout:** at 900 px and wider a fixed navy sidebar is shown; narrower screens use a drawer. Pages are capped at a readable width, forms stack their fields on phones, and tables scroll horizontally.
* **Design:** see `branding/brand-preview.html` for the approved mark. Electric Blue is used only for primary actions and data, teal for progress and completion. The teal diagonal connector from the logo joins steps in progress trackers.
