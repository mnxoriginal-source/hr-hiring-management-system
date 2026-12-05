using HRHiringSystemAPI.Helper;

namespace HRHiringSystemAPI.DTO;

public record ChartPoint(string Label, double Value);

public record AdminDashboardDto(
    int TotalHrUsers, int ActiveHrUsers, int TotalCandidates, int OpenJobs, int ActiveApplications,
    int HiringRequestsInReview, int HiresLast90Days,
    IReadOnlyList<ChartPoint> ApplicationsByStage, IReadOnlyList<ChartPoint> HiringRequestsByStatus,
    IReadOnlyList<ChartPoint> ApplicationsPerMonth, IReadOnlyList<ChartPoint> EmailStatus,
    IReadOnlyList<AuditLogDto> RecentActivity);

public record HrDashboardDto(
    int OpenJobs, int NewApplicationsLast7Days, int ActiveApplications, int UpcomingInterviewCount,
    int HiringRequestsAwaitingMyReview, int PendingMyEvaluations, int OffersAwaitingResponse,
    double? AverageDaysToHire,
    IReadOnlyList<ChartPoint> ApplicationsByStage, IReadOnlyList<ChartPoint> ApplicationsPerJob,
    IReadOnlyList<ChartPoint> ApplicationsPerMonth,
    IReadOnlyList<InterviewDto> UpcomingInterviews, IReadOnlyList<ApplicationListItemDto> RecentApplications);

public record CandidateDashboardDto(
    int ProfileCompletion, IReadOnlyList<string> MissingSections, bool HasCv,
    int TotalApplications, int ActiveApplications, int OffersAwaitingResponse, int UnreadNotifications,
    int ActiveTrainingPlans,
    IReadOnlyList<CandidateInterviewDto> UpcomingInterviews, IReadOnlyList<MyApplicationDto> RecentApplications,
    IReadOnlyList<JobSummaryDto> RecommendedJobs);

public enum ReportType { Pipeline, HiringRequests, Interviews, Hires, Training, Jobs }

public enum ExportFormat { Excel, Pdf }

public class ReportQuery
{
    public ReportType Type { get; set; }
    public DateTime? From { get; set; }
    public DateTime? To { get; set; }
    public int? DepartmentId { get; set; }
    public int? JobId { get; set; }
}

/// <summary>A generic tabular report. The same structure feeds the screen, Excel and PDF.</summary>
public record ReportDto(
    ReportType Type, string Title, string Subtitle, DateTime GeneratedAt, string GeneratedBy,
    IReadOnlyList<string> Columns, IReadOnlyList<IReadOnlyList<string>> Rows,
    IReadOnlyList<ChartPoint> Summary);
