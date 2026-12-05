# Testing

This page records what was actually run, how to run it again, and what the results were on 2026-12-05.
Nothing here is projected: if a check is not listed with a result, it was not run.

## Summary

| Suite | Where | Result |
|---|---|---|
| Backend integration tests (xUnit, real SQL Server test database) | `HRHiringSystemAPI_Following_Your_Style_NET10/HRHiringSystemAPI.Tests` | **43 / 43 passed** |
| Flutter unit and widget tests | `flutter_application_3/flutter_application_3/test` | **36 / 36 passed** |
| `flutter analyze` | Flutter app | **No issues found** |
| Live end-to-end scenario (21 steps) against the running API | script `e2e_seed.js` (see below) | **All checks passed** |
| Manual walkthrough of the web build in a browser | `flutter build web`, served locally | Partial: see "Browser walkthrough" |
| Android release APK build | `flutter build apk --release` | **Built** (61.0 MB); not run on a device |

## 1. Backend tests

Run:

```powershell
cd "D:\HR HIRING MANAGEMENT SYSTEM\HRHiringSystemAPI_Following_Your_Style_NET10"
dotnet test
```

The tests start the API in memory (`WebApplicationFactory`) against a separate, throwaway SQL Server database that is created and dropped by the test run.
The development database `HRHiringManagementDB` is never touched by the tests.

| File | What it proves |
|---|---|
| `AuthTests.cs` | Registration creates candidates only; it cannot take over an Admin/HR email in any letter case and ignores a role field sent by the client. Same 401 for wrong password and unknown email. Weak passwords rejected. Tokens required; tampered tokens rejected. Refresh tokens rotate, and reuse of an old one revokes the session. Logout revokes the refresh token. Changing the password invalidates existing access tokens. A temporary password must be changed before anything else. Forgot-password does not reveal whether an account exists, and reset works with a valid token. Accounts lock after repeated failures. |
| `AuthorizationTests.cs` | Anonymous users cannot create HR accounts. Candidates are refused staff/admin endpoints; HR is refused admin endpoints and candidate self-service. **IDOR:** a candidate cannot read or change another candidate's application, CV or notifications; HR cannot view profiles of candidates who never applied. A deactivated HR user is locked out immediately and cannot refresh. Permission changes take effect on the next request. An HR user with history cannot be deleted but can be deactivated. Hidden job details are not exposed publicly. |
| `CvUploadTests.cs` | A PDF CV is accepted and parsed. An executable renamed to `.pdf` is rejected (content sniffing). Unsupported extensions and oversized files are rejected. HR cannot upload a CV as a candidate. A CV used by an active application cannot be deleted. Candidate account deletion anonymizes data and blocks sign-in. Screening: a perfect match scores high and explains every criterion; missing skills lower the score and are listed; the parser extracts skills, years and education from text. |
| `EndToEndHiringTests.cs` | The full lifecycle from hiring request to hire. Rejection requires a reason, and "changes requested" sends the request back to its creator. A candidate can withdraw and cannot apply to unpublished jobs. |
| `QueryCoverageTests.cs` | Every staff list sort and filter variant executes against SQL Server. Every report builds and exports to Excel and PDF. A report with an inverted date range is rejected. |

Some tests are theories with several cases, which is why 38 test methods produce 43 results.

## 2. Flutter tests

Run:

```powershell
cd "D:\HR HIRING MANAGEMENT SYSTEM\flutter_application_3\flutter_application_3"
flutter analyze
flutter test
```

| File | What it covers |
|---|---|
| `api_client_test.dart` | Bearer token is attached (not on anonymous calls); 204 counts as success; a 401 refreshes once, stores the rotated token and retries; concurrent 401s share one refresh; a rejected refresh ends the session and removes the stored token; ProblemDetails become a readable `ApiException` with code and field errors; 409 keeps the server detail; downloads return bytes and the server file name. |
| `models_and_format_test.dart` | API JSON parsing (paged results, nested models, safe fallbacks), permissions and initials, screening explanation, enum labels, file sizes, pipeline ordering, validators (required, email, password policy, numbers, money), and that dates are sent as the chosen calendar day in UTC. |
| `router_guard_test.dart` | Splash while restoring, public vs. private pages, return-to after sign-in, each role's home, role areas not reachable by other roles (UI only; the API enforces this too), forced password change blocks everything else. |
| `widget_test.dart` | Status chip label; email status rows never claim delivery; bar list; pager; empty state; sign-in form validates before calling the server. |
| `account_menu_test.dart` | Choosing "Sign out" in the account menu signs the user out, **including when the layout switches between compact and wide while the menu is open**. |

### Bug found by browser testing and fixed

In the browser, "Sign out" and "Change password" in the account menu closed the menu but did nothing.
`account_menu_test.dart` reproduced it: if the shell is rebuilt with a different layout while the menu is open, the menu button is disposed and Flutter silently skips `PopupMenuButton.onSelected`.
The menu actions now run from each item's own `onTap`, using the provider container and router captured when the bar is built, and `logout()` always clears the local session even if the server call fails.
The test failed before the fix (0 sign-outs) and passes after it.

## 3. Live end-to-end scenario

`e2e_seed.js` (kept in the session scratchpad, not in the repository) drives the running API at `http://localhost:5188` through the whole business flow, using only the public HTTP API, exactly as the app does.
It reads the admin password from .NET user-secrets and stores the test accounts it creates there too; it never prints passwords.

Result of the last run:

| Step | Check |
|---|---|
| 1 | Admin signed in |
| 2 | HR accounts created with OD / Training / Final permissions |
| 3 | HR signed in and changed temporary passwords |
| 4 | Hiring request drafted |
| 5 | Submitted to OD |
| 6 | The creator and a reviewer for the wrong stage are refused (403) |
| 7 | OD approved |
| 8 | Training approved with training requirements |
| 9 | Final approval: request Approved |
| 10 | Vacancy created from the approved request and published |
| 11 | Vacancy visible on the public job board |
| 12 | Candidates registered; registering with a staff email is refused (409) |
| 13 | Profiles completed |
| 14 | CVs uploaded and parsed (Parsed, Parsed, Parsed) |
| 15 | Applications submitted; a duplicate is refused (409) |
| 16 | Screening score 100 and **the stage stays Applied** (no automatic decision) |
| 17 | Applications moved through the pipeline with history |
| 18 | Technical interview scheduled; the candidate sees it without internal notes |
| 19 | Only the assigned interviewer could submit a scorecard; interview Completed after all scorecards (average 4.6) |
| 20 | Offer sent; hiring before acceptance refused (409); candidate accepted |
| 21 | Hired; vacancy closed automatically; candidate has 7 notifications; training plan created |
| Reports | Excel export 200 (`.xlsx` content type); PDF export 200 (starts with `%PDF-`) |
| Email | 32 Pending, 30 NotConfigured, **0 accepted by a mail server**: no SMTP server is configured, so no email was sent, and the system says so |

Observation: the authentication rate limit (30 requests per minute per client in Development) was hit when the script was run twice back to back. The API returned 429 with code `rate_limited`, as designed; the script was re-run after a minute.

## 4. Browser walkthrough

The release web build was served locally and used in a real browser (desktop width and a narrow width) against the same API and database.

Checked by hand:

- Sign-in screen and validation.
- HR dashboard with real data: to-do list, stat tiles, "Applications per month" column chart, "Active applications by stage" bar list, upcoming interviews, latest applications.
- Applicants list; application detail with the explainable screening breakdown, stage, offer, interview and history.
- Hiring request detail with the approval path (OD, Training, Final).
- Responsive layout at a narrow width (drawer navigation).
- Account menu: the sign-out bug described above was found here.

After the fix the web app was rebuilt and reloaded. The saved session had already ended, so the reload opened the sign-in screen, and the redirect to sign-in worked.
Signing back in to recheck the menu, approving a request through the review dialog, and opening the Admin and Candidate screens were **not** done in the browser: they needed the test account passwords kept in .NET user-secrets, and reading that file was blocked by the tool permission system in this session.
These flows are covered at the API level by the backend tests and the E2E run, and the sign-out fix by `account_menu_test.dart`, but not by a click-through.

## 5. Not tested

- Android and iOS at runtime (no device or emulator run; iOS needs a Mac with Xcode).
- Real email delivery (no SMTP server configured).
- Dark theme and the Arabic UI beyond the sign-in strings.
- Most HR and Admin forms were exercised through the API (tests and E2E script) rather than by clicking through every screen.
