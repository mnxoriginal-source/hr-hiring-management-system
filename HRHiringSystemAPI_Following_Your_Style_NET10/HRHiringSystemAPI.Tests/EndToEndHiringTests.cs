using System.Net;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using HRHiringSystemAPI.Tests.Infrastructure;
using Xunit;

namespace HRHiringSystemAPI.Tests;

/// <summary>
/// The complete hiring scenario, executed only through the public HTTP API with real roles and tokens.
/// Each numbered comment is one step of the acceptance scenario.
/// </summary>
[Collection(ApiCollection.Name)]
public class EndToEndHiringTests(ApiFactory api)
{
    [Fact]
    public async Task Full_hiring_lifecycle_from_request_to_hire()
    {
        // 1. Admin signs in (and is forced to replace the seeded temporary password).
        var admin = await api.AdminAsync();
        Assert.Equal(Roles.Admin, (await admin.GetAsync<UserInfoDto>("/api/auth/me")).Role);

        // 2. Admin creates HR accounts; OD / Training / Final approval are permissions, not account types.
        var (creator, creatorUser) = await api.CreateHrAsync("Hala Recruiter");
        var (od, _) = await api.CreateHrAsync("Omar OD", Permissions.ReviewOD);
        var (training, _) = await api.CreateHrAsync("Tarek Training", Permissions.ReviewTraining);
        var (final, finalUser) = await api.CreateHrAsync("Fatma Final", Permissions.FinalApprove);
        Assert.Contains(Permissions.FinalApprove, finalUser.Permissions);

        // 3. HR signs in (CreateHrAsync already signed in and changed the temporary password).
        Assert.Equal(Roles.HR, (await creator.GetAsync<UserInfoDto>("/api/auth/me")).Role);

        // 4. HR creates a hiring request (Draft).
        var request = await creator.PostAsync<HiringRequestDto>("/api/hiring-requests", Scenario.RequestBody("Senior .NET Engineer"));
        Assert.Equal(HiringRequestStatus.Draft, request.Status);

        // 5. HR submits it → OD stage.
        request = await creator.PostAsync<HiringRequestDto>($"/api/hiring-requests/{request.Id}/submit");
        Assert.Equal(HiringRequestStatus.InReview, request.Status);
        Assert.Equal("OD", request.CurrentStageCode);

        // 6. Wrong reviewers are refused by the backend: the creator, and holders of another stage's permission.
        await creator.ExpectStatusAsync(HttpStatusCode.Forbidden, creator.PostRawAsync($"/api/hiring-requests/{request.Id}/review", new ReviewRequest { Decision = ApprovalDecision.Approved }));
        await training.ExpectStatusAsync(HttpStatusCode.Forbidden, training.PostRawAsync($"/api/hiring-requests/{request.Id}/review", new ReviewRequest { Decision = ApprovalDecision.Approved }));
        // A job cannot be created from a request that is not approved.
        await creator.ExpectStatusAsync(HttpStatusCode.Conflict, creator.PostRawAsync("/api/jobs", Scenario.JobBody(request)));

        // 7. OD approves → Training stage.
        request = await od.PostAsync<HiringRequestDto>($"/api/hiring-requests/{request.Id}/review", new ReviewRequest { Decision = ApprovalDecision.Approved, Comments = "Fits the org design." });
        Assert.Equal("TRAINING", request.CurrentStageCode);

        // 8. Training approves and defines training requirements → Final stage.
        request = await training.PostAsync<HiringRequestDto>($"/api/hiring-requests/{request.Id}/review", new ReviewRequest
        {
            Decision = ApprovalDecision.Approved, Comments = "Onboarding plan defined.",
            TrainingRequirements = [new() { Title = "Company security awareness", Type = TrainingRequirementType.Course, DurationHours = 4 }]
        });
        Assert.Equal("FINAL", request.CurrentStageCode);

        // 9. Final approval → Approved.
        request = await final.PostAsync<HiringRequestDto>($"/api/hiring-requests/{request.Id}/review", new ReviewRequest { Decision = ApprovalDecision.Approved, Comments = "Budget approved." });
        Assert.Equal(HiringRequestStatus.Approved, request.Status);

        // 10. HR creates the vacancy from the approved request and publishes it.
        var job = await creator.PostAsync<JobDto>("/api/jobs", Scenario.JobBody(request));
        Assert.Equal(JobStatus.Draft, job.Status);
        job = await creator.PostAsync<JobDto>($"/api/jobs/{job.Id}/publish");
        Assert.Equal(JobStatus.Published, job.Status);

        // 11. The vacancy appears on the public job board.
        var board = await api.Anonymous().GetAsync<PagedResult<JobSummaryDto>>("/api/jobs?search=Senior%20.NET");
        Assert.Contains(board.Items, j => j.Id == job.Id && j.IsAcceptingApplications);

        // 12. A candidate registers.
        var (candidate, candidateAuth) = await api.RegisterCandidateAsync("Sara Ahmed");

        // 13. The candidate completes the profile.
        var profile = await candidate.PutAsync<CandidateProfileDto>("/api/candidates/me", new UpdateProfileRequest
        {
            FullName = "Sara Ahmed", Phone = "+20 100 000 0000", City = "Cairo", Country = "Egypt",
            Headline = "Backend developer", Summary = "Five years building APIs with .NET.",
            Skills = ["C#", "ASP.NET Core", "SQL Server", "Docker"],
            Educations = [new() { Institution = "Cairo University", Degree = "BSc Computer Science", Level = EducationLevel.Bachelor, StartYear = 2014, EndYear = 2018 }],
            Experiences = [new() { Company = "Nile Tech", Title = "Senior Backend Developer", StartDate = new DateTime(2021, 1, 1), IsCurrent = true }],
            Languages = [new() { Name = "English", Proficiency = "Fluent" }]
        });
        Assert.True(profile.CompletionPercent >= 70, $"completion {profile.CompletionPercent}");

        // 14. The candidate uploads a CV; it is validated and parsed.
        var cv = await Scenario.UploadCvAsync(candidate);
        Assert.Equal(CvParseStatus.Parsed, cv.ParseStatus);
        var parsed = await candidate.GetAsync<CvDetailsDto>($"/api/cvs/{cv.Id}");
        Assert.NotNull(parsed);

        // 15. The candidate applies; a duplicate application is refused.
        var mine = await candidate.PostAsync<MyApplicationDto>("/api/applications", new ApplyRequest { JobId = job.Id, CoverLetter = "I would love to join." });
        var dup = await candidate.PostRawAsync("/api/applications", new ApplyRequest { JobId = job.Id });
        Assert.Equal(HttpStatusCode.Conflict, dup.StatusCode);
        Assert.Equal("already_applied", await ApiClient.ProblemCode(dup));

        // 16. Screening ran automatically, is explainable, and did NOT change the stage (no auto-rejection).
        var detail = await creator.GetAsync<ApplicationDetailDto>($"/api/applications/{mine.Id}");
        Assert.Equal(ApplicationStage.Applied, detail.Stage);
        Assert.NotNull(detail.LatestScreening);
        Assert.Contains("C#", detail.LatestScreening!.MatchedSkills);
        Assert.NotEmpty(detail.LatestScreening.Criteria);
        Assert.All(detail.LatestScreening.Criteria, c => Assert.False(string.IsNullOrWhiteSpace(c.Explanation)));
        // The candidate's view never exposes the score or internal data.
        var candidateView = await candidate.GetRawAsync($"/api/applications/mine/{mine.Id}");
        var candidateJson = await candidateView.Content.ReadAsStringAsync();
        Assert.DoesNotContain("overallScore", candidateJson, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("internalNote", candidateJson, StringComparison.OrdinalIgnoreCase);

        // 17. HR moves the application through the pipeline (with history).
        detail = await creator.PostAsync<ApplicationDetailDto>($"/api/applications/{mine.Id}/stage", new MoveStageRequest { ToStage = ApplicationStage.UnderReview, InternalNote = "Strong CV" });
        detail = await creator.PostAsync<ApplicationDetailDto>($"/api/applications/{mine.Id}/stage", new MoveStageRequest { ToStage = ApplicationStage.Shortlisted });
        Assert.Equal(ApplicationStage.Shortlisted, detail.Stage);
        Assert.True(detail.History.Count >= 3);

        // 18. HR schedules a technical interview; the candidate sees it with candidate-safe fields only.
        var interview = await creator.PostAsync<InterviewDto>("/api/interviews", new ScheduleInterviewRequest
        {
            ApplicationId = mine.Id, Type = InterviewType.Technical, ScheduledStartUtc = DateTime.UtcNow.AddDays(3).Date.AddHours(10),
            DurationMinutes = 60, TimeZoneId = "UTC", Mode = InterviewMode.Online, MeetingLink = "https://meet.example.com/abc",
            Instructions = "Prepare a short project walkthrough.", InternalNotes = "Focus on SQL tuning.",
            InterviewerIds = [final.Auth!.User.Id]
        });
        var candidateInterviews = await candidate.GetAsync<List<CandidateInterviewDto>>("/api/interviews/mine");
        Assert.Contains(candidateInterviews, i => i.Id == interview.Id && i.MeetingLink != null);
        Assert.DoesNotContain("Focus on SQL tuning", await (await candidate.GetRawAsync("/api/interviews/mine")).Content.ReadAsStringAsync());
        Assert.Equal(ApplicationStage.TechnicalInterview, (await creator.GetAsync<ApplicationDetailDto>($"/api/applications/{mine.Id}")).Stage);

        // 19. Only the assigned interviewer can submit the scorecard.
        await creator.ExpectStatusAsync(HttpStatusCode.Forbidden, creator.PostRawAsync($"/api/interviews/{interview.Id}/evaluation", Evaluation()));
        interview = await final.PostAsync<InterviewDto>($"/api/interviews/{interview.Id}/evaluation", Evaluation());
        Assert.Single(interview.Evaluations);
        Assert.Equal(InterviewStatus.Completed, interview.Status); // all assigned interviewers submitted

        // 20. HR sends an offer; hiring before the candidate accepts is refused; the candidate accepts.
        detail = await creator.PostAsync<ApplicationDetailDto>($"/api/applications/{mine.Id}/offer", new CreateOfferRequest
        {
            SalaryAmount = 42000, Currency = "EGP", StartDate = DateTime.UtcNow.AddDays(30), Message = "Welcome aboard!"
        });
        Assert.Equal(ApplicationStage.Offer, detail.Stage);
        await creator.ExpectStatusAsync(HttpStatusCode.Conflict, creator.PostRawAsync($"/api/applications/{mine.Id}/stage", new MoveStageRequest { ToStage = ApplicationStage.Hired }));
        mine = await candidate.PostAsync<MyApplicationDto>($"/api/applications/mine/{mine.Id}/offer-response", new OfferResponseRequest { Accept = true, Note = "Thank you!" });
        Assert.Equal(OfferStatus.Accepted, mine.Offer!.Status);

        // 21. HR marks the candidate Hired; the vacancy (1 opening) closes; the candidate is notified;
        //     a training plan is created for the new hire; dashboards and reports reflect the hire.
        detail = await creator.PostAsync<ApplicationDetailDto>($"/api/applications/{mine.Id}/stage", new MoveStageRequest { ToStage = ApplicationStage.Hired });
        Assert.Equal(ApplicationStage.Hired, detail.Stage);
        Assert.Equal(JobStatus.Closed, (await creator.GetAsync<JobDto>($"/api/jobs/{job.Id}")).Status);
        mine = await candidate.GetAsync<MyApplicationDto>($"/api/applications/mine/{mine.Id}");
        Assert.Equal("Hired", mine.Status);
        Assert.True(mine.IsClosed);

        var notes = await candidate.GetAsync<PagedResult<NotificationDto>>("/api/notifications?pageSize=50");
        Assert.Contains(notes.Items, n => n.Type == nameof(NotificationType.Interview));
        Assert.Contains(notes.Items, n => n.Type == nameof(NotificationType.Decision));

        var plan = await creator.PostAsync<TrainingPlanDto>("/api/training/plans", new TrainingPlanRequest
        {
            Title = "Onboarding — Senior .NET Engineer", HiringRequestId = request.Id, ApplicationId = mine.Id,
            Items = [new() { Title = "Company security awareness" }, new() { Title = "Codebase walkthrough" }]
        });
        Assert.Equal("Sara Ahmed", plan.TraineeName);
        plan = await creator.PostAsync<TrainingPlanDto>($"/api/training/plans/{plan.Id}/items/{plan.Items[0].Id}", new TrainingItemProgressRequest { IsCompleted = true });
        Assert.Equal(50, plan.ProgressPercent);
        Assert.Contains(await candidate.GetAsync<List<TrainingPlanDto>>("/api/training/mine"), p => p.Id == plan.Id);

        var hrDash = await creator.GetAsync<HrDashboardDto>("/api/dashboard/hr");
        Assert.NotNull(hrDash.AverageDaysToHire);
        var adminDash = await admin.GetAsync<AdminDashboardDto>("/api/dashboard/admin");
        Assert.True(adminDash.HiresLast90Days >= 1);
        var candDash = await candidate.GetAsync<CandidateDashboardDto>("/api/dashboard/candidate");
        Assert.Equal(1, candDash.TotalApplications);

        var report = await creator.GetAsync<ReportDto>($"/api/reports?type=Hires&jobId={job.Id}");
        Assert.Single(report.Rows);
        var xlsx = await creator.GetRawAsync($"/api/reports/export?type=Hires&format=Excel&jobId={job.Id}");
        await ApiClient.EnsureOk(xlsx);
        var xlsxBytes = await xlsx.Content.ReadAsByteArrayAsync();
        Assert.Equal((byte)'P', xlsxBytes[0]); // ZIP container "PK"
        Assert.Equal((byte)'K', xlsxBytes[1]);
        var pdf = await creator.GetRawAsync($"/api/reports/export?type=Hires&format=Pdf&jobId={job.Id}");
        await ApiClient.EnsureOk(pdf);
        Assert.StartsWith("%PDF", System.Text.Encoding.ASCII.GetString((await pdf.Content.ReadAsByteArrayAsync())[..4]));

        // Audit trail captured the key actions.
        var audit = await admin.GetAsync<PagedResult<AuditLogDto>>("/api/admin/audit-logs?pageSize=100");
        Assert.Contains(audit.Items, a => a.Action == "offer.accepted");
        _ = candidateAuth;
        _ = creatorUser;
    }

    private static EvaluationRequest Evaluation() => new()
    {
        TechnicalScore = 5, CommunicationScore = 4, ProblemSolvingScore = 4, ExperienceScore = 5, JobSuitabilityScore = 4,
        Recommendation = Recommendation.StrongHire, Strengths = "Deep .NET knowledge", Concerns = "None"
    };

    [Fact]
    public async Task Rejection_requires_a_reason_and_requests_needing_changes_go_back_to_the_creator()
    {
        var s = await Scenario.CreateAsync(api);
        var hr = await s.Creator.PostAsync<HiringRequestDto>("/api/hiring-requests", Scenario.RequestBody("QA Engineer"));
        hr = await s.Creator.PostAsync<HiringRequestDto>($"/api/hiring-requests/{hr.Id}/submit");
        await s.Reviewer.ExpectStatusAsync(HttpStatusCode.BadRequest,
            s.Reviewer.PostRawAsync($"/api/hiring-requests/{hr.Id}/review", new ReviewRequest { Decision = ApprovalDecision.ChangesRequested }));
        hr = await s.Reviewer.PostAsync<HiringRequestDto>($"/api/hiring-requests/{hr.Id}/review",
            new ReviewRequest { Decision = ApprovalDecision.ChangesRequested, Comments = "Clarify the budget." });
        Assert.Equal(HiringRequestStatus.ChangesRequested, hr.Status);
        hr = await s.Creator.PutAsync<HiringRequestDto>($"/api/hiring-requests/{hr.Id}", Scenario.RequestBody("QA Engineer II"));
        hr = await s.Creator.PostAsync<HiringRequestDto>($"/api/hiring-requests/{hr.Id}/submit");
        Assert.Equal("OD", hr.CurrentStageCode);

        var job = await s.PublishedJobAsync("Data Analyst");
        var (candidate, _) = await api.RegisterCandidateAsync("Rejected Candidate");
        var app = await candidate.PostAsync<MyApplicationDto>("/api/applications", new ApplyRequest { JobId = job.Id });
        await s.Creator.ExpectStatusAsync(HttpStatusCode.BadRequest,
            s.Creator.PostRawAsync($"/api/applications/{app.Id}/stage", new MoveStageRequest { ToStage = ApplicationStage.Rejected }));
        await s.Creator.PostAsync<ApplicationDetailDto>($"/api/applications/{app.Id}/stage",
            new MoveStageRequest { ToStage = ApplicationStage.Rejected, Reason = "Missing required experience." });
        var mine = await candidate.GetAsync<MyApplicationDto>($"/api/applications/mine/{app.Id}");
        Assert.Equal("Not selected", mine.Status);
        Assert.DoesNotContain("Missing required experience", await (await candidate.GetRawAsync($"/api/applications/mine/{app.Id}")).Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task Candidate_can_withdraw_and_cannot_apply_to_unpublished_jobs()
    {
        var s = await Scenario.CreateAsync(api);
        var job = await s.PublishedJobAsync("Frontend Developer");
        var (candidate, _) = await api.RegisterCandidateAsync("Withdrawing Candidate");
        var app = await candidate.PostAsync<MyApplicationDto>("/api/applications", new ApplyRequest { JobId = job.Id });
        app = await candidate.PostAsync<MyApplicationDto>($"/api/applications/mine/{app.Id}/withdraw", new { reason = "Accepted another offer" });
        Assert.Equal("Withdrawn", app.Status);

        await s.Creator.PostAsync<JobDto>($"/api/jobs/{job.Id}/unpublish");
        var (other, _) = await api.RegisterCandidateAsync("Late Candidate");
        await other.ExpectStatusAsync(HttpStatusCode.NotFound, other.PostRawAsync("/api/applications", new ApplyRequest { JobId = job.Id }));
        await other.ExpectStatusAsync(HttpStatusCode.NotFound, other.GetRawAsync($"/api/jobs/{job.Id}"));
    }
}
