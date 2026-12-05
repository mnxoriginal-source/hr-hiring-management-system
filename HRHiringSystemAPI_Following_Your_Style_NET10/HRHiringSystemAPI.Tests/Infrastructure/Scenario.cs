using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Models;
using Xunit;

namespace HRHiringSystemAPI.Tests.Infrastructure;

/// <summary>Reusable setup: two HR users and an approved, published vacancy created through the real API.</summary>
public sealed class Scenario
{
    public required ApiClient Creator { get; init; }
    public required HrUserDto CreatorUser { get; init; }
    public required ApiClient Reviewer { get; init; }
    public required HrUserDto ReviewerUser { get; init; }

    public static async Task<Scenario> CreateAsync(ApiFactory api)
    {
        var (creator, creatorUser) = await api.CreateHrAsync("Hr Creator");
        var (reviewer, reviewerUser) = await api.CreateHrAsync("Hr Reviewer", Permissions.All);
        return new Scenario { Creator = creator, CreatorUser = creatorUser, Reviewer = reviewer, ReviewerUser = reviewerUser };
    }

    public static HiringRequestUpsert RequestBody(string title = "Backend Developer") => new()
    {
        Title = title, DepartmentId = 1, Headcount = 1, EmploymentType = EmploymentType.FullTime, WorkMode = WorkMode.Hybrid,
        Location = "Cairo", Description = "Build and maintain the hiring platform APIs.", Reason = "Team growth for the new product line.",
        MinExperienceYears = 3, EducationLevel = EducationLevel.Bachelor, SalaryMin = 30000, SalaryMax = 45000, Currency = "EGP",
        Priority = Priority.High, ExpectedHireDate = DateTime.UtcNow.AddDays(60),
        Skills = [new() { Name = "C#" }, new() { Name = "ASP.NET Core" }, new() { Name = "SQL Server" }, new() { Name = "Kubernetes", IsRequired = false }]
    };

    public async Task<HiringRequestDto> ApprovedRequestAsync(string title = "Backend Developer")
    {
        var hr = await Creator.PostAsync<HiringRequestDto>("/api/hiring-requests", RequestBody(title));
        hr = await Creator.PostAsync<HiringRequestDto>($"/api/hiring-requests/{hr.Id}/submit");
        hr = await Reviewer.PostAsync<HiringRequestDto>($"/api/hiring-requests/{hr.Id}/review", new ReviewRequest { Decision = ApprovalDecision.Approved, Comments = "OD ok" });
        hr = await Reviewer.PostAsync<HiringRequestDto>($"/api/hiring-requests/{hr.Id}/review", new ReviewRequest
        {
            Decision = ApprovalDecision.Approved, Comments = "Training defined",
            TrainingRequirements = [new() { Title = "Secure coding basics", Type = TrainingRequirementType.Course, DurationHours = 8 }]
        });
        hr = await Reviewer.PostAsync<HiringRequestDto>($"/api/hiring-requests/{hr.Id}/review", new ReviewRequest { Decision = ApprovalDecision.Approved, Comments = "Final ok" });
        Assert.Equal(HiringRequestStatus.Approved, hr.Status);
        return hr;
    }

    public static JobUpsert JobBody(HiringRequestDto hr) => new()
    {
        HiringRequestId = hr.Id, Title = hr.Title, DepartmentId = hr.DepartmentId, Description = hr.Description,
        MinExperienceYears = hr.MinExperienceYears, EducationLevel = hr.EducationLevel, EmploymentType = hr.EmploymentType,
        WorkMode = hr.WorkMode, Location = hr.Location, SalaryMin = hr.SalaryMin, SalaryMax = hr.SalaryMax, Currency = hr.Currency,
        Openings = 1, ApplicationDeadline = DateTime.UtcNow.AddDays(30),
        Skills = [new() { Name = "C#" }, new() { Name = "ASP.NET Core" }, new() { Name = "SQL Server" }, new() { Name = "Kubernetes", IsRequired = false }],
        RequiredCertifications = ["Azure Developer Associate"]
    };

    public async Task<JobDto> PublishedJobAsync(string title = "Backend Developer")
    {
        var hr = await ApprovedRequestAsync(title);
        var job = await Creator.PostAsync<JobDto>("/api/jobs", JobBody(hr));
        return await Creator.PostAsync<JobDto>($"/api/jobs/{job.Id}/publish");
    }

    public static async Task<CvDocumentDto> UploadCvAsync(ApiClient candidate, byte[]? docx = null)
    {
        var response = await candidate.Http.PostAsync("/api/candidates/me/cvs",
            TestDocuments.Form(docx ?? TestDocuments.Docx(), "my-cv.docx", TestDocuments.DocxType));
        return await ApiClient.Read<CvDocumentDto>(response);
    }
}
