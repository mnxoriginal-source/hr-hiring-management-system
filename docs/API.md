# API reference

Base URL in development: `http://localhost:5188`. Interactive documentation with request and response schemas is at `/swagger` (Development only). JSON uses camelCase, and enums are sent and returned as strings (for example `"InReview"`). Lists are paged as `{ items, page, pageSize, totalCount }` and take `page`, `pageSize` (at most 100), `search`, `sortBy` and `desc`.

Errors use ProblemDetails: `{ status, title, detail, code, errors }`. Common codes: `validation_failed`, `not_found`, `forbidden`, `email_taken`, `invalid_credentials`, `account_locked`, `account_inactive`, `password_change_required`, `invalid_refresh_token`, `already_applied`, `job_closed`, `deadline_passed`, `unsupported_file_type`, `invalid_file_content`, `file_too_large`, `invalid_transition`, `use_offer_endpoint`, `stage_in_use`, `items_incomplete`, `rate_limited`.

Roles: **A** = Admin, **H** = HR, **C** = Candidate, **anon** = no sign-in.

## Auth `api/auth`
| Method | Path | Who | Purpose |
|---|---|---|---|
| POST | `register` | anon | Create a Candidate account (409 if the email exists) |
| POST | `login` | anon | Returns access and refresh tokens plus the user |
| POST | `refresh` | anon | Rotate the refresh token |
| POST | `logout` / `logout-all` | signed in | Revoke this session / all sessions |
| GET | `me` | signed in | Current user |
| POST | `change-password` | signed in | Also clears "must change password" and revokes other sessions |
| POST | `forgot-password` / `reset-password` | anon | Email-based reset (same response whether the email exists or not) |

## Admin `api/admin` (A)
`GET/POST hr-users`, `GET/PUT/DELETE hr-users/{id}`, `POST hr-users/{id}/activate|deactivate|reset-password`, `GET audit-logs`, `GET/PUT approval-stages`, `GET/PUT screening-weights`.

`api/departments`: `GET` (anon; `includeInactive` for staff), `POST`, `PUT {id}`, `DELETE {id}` (A).
`api/users/hr-directory`: `GET` (A, H). Active HR users, for choosing interviewers.

## Hiring requests `api/hiring-requests`
`GET` (A, H; filters `status`, `departmentId`, `priority`, `awaitingMyReview`, `mine`), `GET {id}`, `POST` (H), `PUT {id}` (H, creator, Draft or ChangesRequested), `POST {id}/submit` (H), `POST {id}/review` (H with the current stage's permission: `{ decision, comments, trainingRequirements? }`), `POST {id}/cancel`.

## Vacancies `api/jobs`
`GET` (anon, published only), `GET {id}` (anon; HR fields only for staff), `GET manage` (A, H), `POST` (H, needs an approved request), `PUT {id}`, `POST {id}/publish|unpublish|close` (H), `POST {id}/archive` (A, H), `GET/PUT {id}/pipeline` (Kanban / enabled stages), `GET saved`, `POST/DELETE {id}/save` (C).

## Candidates and CVs
`api/candidates`: `GET/PUT me`, `GET/POST me/cvs` (multipart field `file`, PDF or DOCX, 5 MB), `POST me/cvs/{id}/current`, `DELETE me/cvs/{id}`, `POST me/delete` (password required), `GET {id}` (A, H).
`api/cvs`: `GET {id}/download` (owner, A, H), `GET {id}` (parsed data), `PUT {id}/parsed` (H; correct the parsed data).

## Applications `api/applications`
Candidate: `POST` (apply), `GET mine`, `GET mine/{id}`, `POST mine/{id}/cv`, `POST mine/{id}/withdraw`, `POST mine/{id}/offer-response` (`{ accept, note }`).
Staff: `GET` (filters `jobId`, `stage`, `departmentId`; `sortBy` = `score`, `name`, `updated`), `GET {id}`, `POST {id}/stage` (H: `{ toStage, reason, internalNote, candidateMessage }`), `POST {id}/offer` (H), `POST {id}/screening` (H; re-run), `GET {id}/screening` (history), `POST screening/{id}/review` (H).

## Interviews `api/interviews`
`GET` (A, H; `upcoming`, `assignedToMe`, `status`, `from`, `to`), `GET {id}`, `GET mine` (C), `POST` (H, schedule), `PUT {id}` (H, reschedule), `POST {id}/cancel` (H, reason), `POST {id}/complete` (H), `POST {id}/evaluation` (assigned interviewer).

## Training `api/training`
`GET programs`, `POST programs`, `PUT programs/{id}`, `GET plans`, `GET plans/{id}`, `POST plans`, `PUT plans/{id}`, `POST plans/{id}/status`, `POST plans/{id}/items/{itemId}` (H to change; A, H to read), `GET mine` (C).

## Notifications, dashboards and reports
`api/notifications`: `GET` (`unreadOnly`), `GET unread-count`, `POST {id}/read`, `POST read-all`. Each user sees only their own.
`api/dashboard`: `GET admin` (A), `GET hr` (A, H), `GET candidate` (C).
`api/reports`: `GET` (A, H; `type` = Pipeline, HiringRequests, Interviews, Hires, Training or Jobs; `from`, `to`, `departmentId`, `jobId`), `GET export?format=Excel|Pdf` (same filters, returns a file).

## Health
`GET /health` (anon): `Healthy` when the database is reachable.
