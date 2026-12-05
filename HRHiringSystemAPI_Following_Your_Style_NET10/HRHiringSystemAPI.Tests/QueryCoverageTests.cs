using System.Net;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Tests.Infrastructure;
using Xunit;

namespace HRHiringSystemAPI.Tests;

/// <summary>
/// Executes every list, sort, filter, dashboard and report variant against SQL Server, so that any
/// query EF Core cannot translate fails here instead of in production.
/// </summary>
[Collection(ApiCollection.Name)]
public class QueryCoverageTests(ApiFactory api)
{
    [Fact]
    public async Task All_staff_list_sort_and_filter_variants_execute()
    {
        var s = await Scenario.CreateAsync(api);
        var job = await s.PublishedJobAsync("Coverage Role");
        var (cand, _) = await api.RegisterCandidateAsync("Coverage Candidate");
        await Scenario.UploadCvAsync(cand);
        await cand.PostAsync<MyApplicationDto>("/api/applications", new ApplyRequest { JobId = job.Id });
        var admin = await api.AdminAsync();

        string[] hrUrls =
        [
            "/api/applications", "/api/applications?sortBy=score&desc=true", "/api/applications?sortBy=score", "/api/applications?sortBy=name",
            "/api/applications?sortBy=updated&desc=true", $"/api/applications?jobId={job.Id}&stage=Applied&departmentId=1&search=Coverage",
            "/api/jobs/manage", "/api/jobs/manage?sortBy=deadline", "/api/jobs/manage?sortBy=title&desc=true", "/api/jobs/manage?sortBy=applications&desc=true",
            "/api/jobs/manage?sortBy=created&status=Published&search=Coverage", $"/api/jobs/{job.Id}/pipeline",
            "/api/hiring-requests", "/api/hiring-requests?awaitingMyReview=true", "/api/hiring-requests?mine=true&sortBy=expected&desc=true",
            "/api/hiring-requests?status=Approved&priority=High&search=Coverage",
            "/api/interviews", "/api/interviews?upcoming=true", "/api/interviews?upcoming=false&assignedToMe=true&desc=true",
            "/api/training/programs?includeInactive=true", "/api/training/plans", "/api/training/plans?status=Planned&search=x",
            "/api/users/hr-directory", "/api/departments?includeInactive=true", "/api/notifications", "/api/notifications/unread-count",
            "/api/dashboard/hr"
        ];
        foreach (var url in hrUrls)
            Assert.True((await s.Creator.GetRawAsync(url)).StatusCode == HttpStatusCode.OK, $"HR GET {url}");

        string[] adminUrls =
        [
            "/api/dashboard/admin", "/api/admin/hr-users", "/api/admin/hr-users?search=Hr&isActive=true", "/api/admin/audit-logs",
            "/api/admin/audit-logs?action=auth.login", "/api/admin/approval-stages", "/api/admin/screening-weights"
        ];
        foreach (var url in adminUrls)
            Assert.True((await admin.GetRawAsync(url)).StatusCode == HttpStatusCode.OK, $"Admin GET {url}");

        string[] candidateUrls =
        [
            "/api/dashboard/candidate", "/api/applications/mine", "/api/interviews/mine", "/api/training/mine", "/api/candidates/me",
            "/api/candidates/me/cvs", "/api/jobs/saved", "/api/jobs?sortBy=deadline", "/api/jobs?search=Coverage&workMode=Hybrid&employmentType=FullTime&location=Cairo&departmentId=1"
        ];
        await cand.PostOkAsync($"/api/jobs/{job.Id}/save");
        foreach (var url in candidateUrls)
            Assert.True((await cand.GetRawAsync(url)).StatusCode == HttpStatusCode.OK, $"Candidate GET {url}");
    }

    [Theory]
    [InlineData(ReportType.Pipeline)]
    [InlineData(ReportType.HiringRequests)]
    [InlineData(ReportType.Interviews)]
    [InlineData(ReportType.Hires)]
    [InlineData(ReportType.Training)]
    [InlineData(ReportType.Jobs)]
    public async Task Every_report_builds_and_exports_to_excel_and_pdf(ReportType type)
    {
        var (hr, _) = await api.CreateHrAsync("Report Hr");
        var from = DateTime.UtcNow.AddDays(-30).ToString("yyyy-MM-dd");
        var report = await hr.GetAsync<ReportDto>($"/api/reports?type={type}&from={from}&departmentId=1");
        Assert.Equal(type, report.Type);
        Assert.NotEmpty(report.Columns);

        var xlsx = await hr.GetRawAsync($"/api/reports/export?type={type}&format=Excel");
        await ApiClient.EnsureOk(xlsx);
        Assert.Equal("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", xlsx.Content.Headers.ContentType?.MediaType);

        var pdf = await hr.GetRawAsync($"/api/reports/export?type={type}&format=Pdf");
        await ApiClient.EnsureOk(pdf);
        var bytes = await pdf.Content.ReadAsByteArrayAsync();
        Assert.StartsWith("%PDF", System.Text.Encoding.ASCII.GetString(bytes[..4]));
    }

    [Fact]
    public async Task Report_rejects_inverted_date_range()
    {
        var (hr, _) = await api.CreateHrAsync("Range Hr");
        await hr.ExpectStatusAsync(HttpStatusCode.BadRequest, hr.GetRawAsync("/api/reports?type=Pipeline&from=2026-05-01&to=2026-01-01"));
    }
}
