# HR Hiring System API (.NET 10)

Project structure intentionally follows the supplied GymManagementSystemAPI sample: Controllers, DTO, Models, Data/AppDbContext, Data/Configration, Repo/IGeneric + Generic + specialized repositories, Helper/ProfileMapping, and Program.cs.

## Requirements
- Visual Studio with .NET 10 SDK
- SQL Server / LocalDB

## Run
1. Open `HRHiringSystemAPI.sln`.
2. Check `appsettings.json` connection string.
3. Restore NuGet packages and press F5.
4. Swagger opens at `/swagger`.

Database tables are created on first run using `EnsureCreated` (no migrations required for this starter version).

## Default Admin
- Email: `admin@hrhiring.com`
- Password: `Admin@123`

Admin row is seeded with ASP.NET PasswordHasher. Do not use these credentials in production; change them before deployment.

## Main endpoints
- `POST /api/auth/register` Applicant registration
- `POST /api/auth/login` Applicant / HR / Admin login (returns JWT)
- `GET,POST,PUT,DELETE /api/jobs`
- `GET,POST,PUT,DELETE /api/applicants`
- `GET,POST,PUT,DELETE /api/applications` and `PUT /api/applications/{id}/status`
- `GET,POST /api/interviews`, `PUT /api/interviews/{id}/result`
- `GET,POST /api/evaluations`
- `GET,POST /api/trainingplans`, `PUT /api/trainingplans/{id}/status`
- `GET /api/notifications/{userId}`, `PUT /api/notifications/{id}/read`
- `GET /api/reports/summary`
- `GET,POST,DELETE /api/admin/hrs`, `GET /api/admin/dashboard`

Note: This version follows the sample's repository/controller style and provides the independent API foundation. JWT token generation is included; endpoint authorization policies and CV file storage are subsequent hardening tasks. Swagger currently documents endpoints without requiring a token so they can be tested immediately.
