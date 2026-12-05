using System.Net;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using HRHiringSystemAPI.Tests.Infrastructure;
using Xunit;

namespace HRHiringSystemAPI.Tests;

/// <summary>Role checks and IDOR (insecure direct object reference) protection — all enforced by the backend.</summary>
[Collection(ApiCollection.Name)]
public class AuthorizationTests(ApiFactory api)
{
    [Fact]
    public async Task Anonymous_cannot_create_hr_accounts()
    {
        var r = await api.Anonymous().PostRawAsync("/api/admin/hr-users",
            new CreateHrUserRequest { FullName = "Evil Hr", Email = "evil@tests.local", Password = "Evil12345a" });
        Assert.Equal(HttpStatusCode.Unauthorized, r.StatusCode);
    }

    [Fact]
    public async Task Candidate_is_forbidden_from_staff_and_admin_endpoints()
    {
        var (c, _) = await api.RegisterCandidateAsync("Curious Candidate");
        foreach (var url in new[] { "/api/admin/hr-users", "/api/admin/audit-logs", "/api/hiring-requests", "/api/applications", "/api/jobs/manage",
                     "/api/interviews", "/api/training/plans", "/api/reports?type=Pipeline", "/api/dashboard/hr", "/api/dashboard/admin", "/api/users/hr-directory" })
            Assert.True((await c.GetRawAsync(url)).StatusCode == HttpStatusCode.Forbidden, url);
        await c.ExpectStatusAsync(HttpStatusCode.Forbidden, c.PostRawAsync("/api/admin/hr-users",
            new CreateHrUserRequest { FullName = "Self Promo", Email = "self@tests.local", Password = "Self12345a" }));
        await c.ExpectStatusAsync(HttpStatusCode.Forbidden, c.PostRawAsync("/api/hiring-requests", Scenario.RequestBody()));
    }

    [Fact]
    public async Task Hr_is_forbidden_from_admin_endpoints_and_candidate_self_service()
    {
        var (hr, _) = await api.CreateHrAsync("Plain Hr");
        foreach (var url in new[] { "/api/admin/hr-users", "/api/admin/audit-logs", "/api/admin/screening-weights", "/api/dashboard/admin", "/api/candidates/me", "/api/applications/mine" })
            Assert.True((await hr.GetRawAsync(url)).StatusCode == HttpStatusCode.Forbidden, url);
        await hr.ExpectStatusAsync(HttpStatusCode.Forbidden, hr.PostRawAsync("/api/departments", new DepartmentRequest { Name = "Rogue" }));
    }

    [Fact]
    public async Task Candidate_cannot_read_or_change_another_candidates_application_cv_or_notifications()
    {
        var s = await Scenario.CreateAsync(api);
        var job = await s.PublishedJobAsync("Support Engineer");
        var (alice, _) = await api.RegisterCandidateAsync("Alice");
        var (bob, _) = await api.RegisterCandidateAsync("Bob");
        var cv = await Scenario.UploadCvAsync(alice);
        var app = await alice.PostAsync<MyApplicationDto>("/api/applications", new ApplyRequest { JobId = job.Id });

        await bob.ExpectStatusAsync(HttpStatusCode.NotFound, bob.GetRawAsync($"/api/applications/mine/{app.Id}"));
        await bob.ExpectStatusAsync(HttpStatusCode.NotFound, bob.PostRawAsync($"/api/applications/mine/{app.Id}/withdraw", new { }));
        await bob.ExpectStatusAsync(HttpStatusCode.Forbidden, bob.GetRawAsync($"/api/applications/{app.Id}"));
        var download = await bob.GetRawAsync($"/api/cvs/{cv.Id}/download");
        Assert.True(download.StatusCode is HttpStatusCode.NotFound or HttpStatusCode.Forbidden, $"CV download returned {(int)download.StatusCode}");
        var details = await bob.GetRawAsync($"/api/cvs/{cv.Id}");
        Assert.True(details.StatusCode is HttpStatusCode.NotFound or HttpStatusCode.Forbidden);
        await bob.ExpectStatusAsync(HttpStatusCode.NotFound, bob.Http.DeleteAsync($"/api/candidates/me/cvs/{cv.Id}"));
        // Bob cannot attach Alice's CV to his own application.
        var bobApp = await bob.PostAsync<MyApplicationDto>("/api/applications", new ApplyRequest { JobId = job.Id });
        await bob.ExpectStatusAsync(HttpStatusCode.BadRequest, bob.PostRawAsync($"/api/applications/mine/{bobApp.Id}/cv", new AttachCvRequest { CvDocumentId = cv.Id }));

        var aliceNotes = await alice.GetAsync<PagedResult<NotificationDto>>("/api/notifications");
        Assert.NotEmpty(aliceNotes.Items);
        await bob.ExpectStatusAsync(HttpStatusCode.NotFound, bob.PostRawAsync($"/api/notifications/{aliceNotes.Items[0].Id}/read"));

        // The owner and HR can still access it.
        Assert.Equal(HttpStatusCode.OK, (await alice.GetRawAsync($"/api/cvs/{cv.Id}/download")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await s.Creator.GetRawAsync($"/api/cvs/{cv.Id}/download")).StatusCode);
    }

    [Fact]
    public async Task Hr_cannot_view_profiles_of_candidates_who_never_applied()
    {
        var (hr, _) = await api.CreateHrAsync("Nosy Hr");
        var (_, auth) = await api.RegisterCandidateAsync("Private Person");
        await hr.ExpectStatusAsync(HttpStatusCode.NotFound, hr.GetRawAsync($"/api/candidates/{auth.User.Id}"));
    }

    [Fact]
    public async Task Deactivated_hr_is_locked_out_immediately_and_cannot_refresh()
    {
        var admin = await api.AdminAsync();
        var (hr, user) = await api.CreateHrAsync("Leaving Hr");
        Assert.Equal(HttpStatusCode.OK, (await hr.GetRawAsync("/api/hiring-requests")).StatusCode);
        await admin.PostAsync<HrUserDto>($"/api/admin/hr-users/{user.Id}/deactivate");
        Assert.Equal(HttpStatusCode.Unauthorized, (await hr.GetRawAsync("/api/hiring-requests")).StatusCode);
        var refresh = await api.Anonymous().PostRawAsync("/api/auth/refresh", new RefreshRequest { RefreshToken = hr.Auth!.RefreshToken });
        Assert.Equal(HttpStatusCode.Unauthorized, refresh.StatusCode);
        var login = await api.Anonymous().PostRawAsync("/api/auth/login", new LoginRequest { Email = hr.Email!, Password = hr.Password! });
        Assert.NotEqual(HttpStatusCode.OK, login.StatusCode);
    }

    [Fact]
    public async Task Permission_changes_take_effect_on_the_next_request()
    {
        var admin = await api.AdminAsync();
        var s = await Scenario.CreateAsync(api);
        var (reviewer, user) = await api.CreateHrAsync("Od Reviewer", Permissions.ReviewOD);
        var hr = await s.Creator.PostAsync<HiringRequestDto>("/api/hiring-requests", Scenario.RequestBody("Ops Engineer"));
        hr = await s.Creator.PostAsync<HiringRequestDto>($"/api/hiring-requests/{hr.Id}/submit");

        await admin.PutAsync<HrUserDto>($"/api/admin/hr-users/{user.Id}", new UpdateHrUserRequest
        {
            FullName = user.FullName, Email = user.Email, Position = user.Position, DepartmentId = user.DepartmentId, Permissions = []
        });
        // The old token carried the permission claim; it must no longer work.
        var r = await reviewer.PostRawAsync($"/api/hiring-requests/{hr.Id}/review", new ReviewRequest { Decision = ApprovalDecision.Approved });
        Assert.True(r.StatusCode is HttpStatusCode.Unauthorized or HttpStatusCode.Forbidden, $"got {(int)r.StatusCode}");
    }

    [Fact]
    public async Task Admin_cannot_delete_an_hr_user_with_history_but_can_deactivate()
    {
        var admin = await api.AdminAsync();
        var s = await Scenario.CreateAsync(api);
        await s.Creator.PostAsync<HiringRequestDto>("/api/hiring-requests", Scenario.RequestBody("History Holder"));
        var del = await admin.Http.DeleteAsync($"/api/admin/hr-users/{s.CreatorUser.Id}");
        Assert.Equal(HttpStatusCode.Conflict, del.StatusCode);
        Assert.Equal("has_history", await ApiClient.ProblemCode(del));
    }

    [Fact]
    public async Task Hidden_job_details_are_not_exposed_publicly()
    {
        var s = await Scenario.CreateAsync(api);
        var hr = await s.ApprovedRequestAsync("Draft Only Role");
        var draft = await s.Creator.PostAsync<JobDto>("/api/jobs", Scenario.JobBody(hr));
        await api.Anonymous().ExpectStatusAsync(HttpStatusCode.NotFound, api.Anonymous().GetRawAsync($"/api/jobs/{draft.Id}"));
        var board = await api.Anonymous().GetAsync<PagedResult<JobSummaryDto>>("/api/jobs?pageSize=100");
        Assert.DoesNotContain(board.Items, j => j.Id == draft.Id);
    }
}
