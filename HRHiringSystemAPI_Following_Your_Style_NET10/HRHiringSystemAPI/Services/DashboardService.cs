using HRHiringSystemAPI.Data;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HRHiringSystemAPI.Services;

/// <summary>Role dashboards. Every number comes from the database; nothing is mocked.</summary>
public class DashboardService(
    AppDbContext db, ICurrentUser current, CandidateService candidates, ApplicationService applications,
    InterviewService interviews)
{
    private IQueryable<int> UserIdsInRole(string role) =>
        from ur in db.UserRoles
        join r in db.Roles on ur.RoleId equals r.Id
        where r.Name == role
        select ur.UserId;

    private static readonly ApplicationStage[] Closed = [ApplicationStage.Hired, ApplicationStage.Rejected, ApplicationStage.Withdrawn];

    private async Task<List<ChartPoint>> StageCountsAsync(IQueryable<Application> q, CancellationToken ct)
    {
        var counts = await q.GroupBy(a => a.Stage).Select(g => new { g.Key, Count = g.Count() }).ToListAsync(ct);
        return Enum.GetValues<ApplicationStage>()
            .Select(s => new ChartPoint(s.ToString(), counts.FirstOrDefault(c => c.Key == s)?.Count ?? 0)).ToList();
    }

    private async Task<List<ChartPoint>> MonthlyApplicationsAsync(IQueryable<Application> q, CancellationToken ct)
    {
        var now = DateTime.UtcNow;
        var start = new DateTime(now.Year, now.Month, 1, 0, 0, 0, DateTimeKind.Utc).AddMonths(-5);
        var rows = await q.Where(a => a.AppliedAt >= start)
            .GroupBy(a => new { a.AppliedAt.Year, a.AppliedAt.Month })
            .Select(g => new { g.Key.Year, g.Key.Month, Count = g.Count() }).ToListAsync(ct);
        return Enumerable.Range(0, 6).Select(i => start.AddMonths(i))
            .Select(m => new ChartPoint(m.ToString("MMM yyyy"), rows.FirstOrDefault(r => r.Year == m.Year && r.Month == m.Month)?.Count ?? 0))
            .ToList();
    }

    public async Task<AdminDashboardDto> AdminAsync(CancellationToken ct)
    {
        var hrIds = UserIdsInRole(Roles.HR);
        var candidateIds = UserIdsInRole(Roles.Candidate);
        var since90 = DateTime.UtcNow.AddDays(-90);

        var hrStatus = await db.HiringRequests.GroupBy(h => h.Status).Select(g => new { g.Key, Count = g.Count() }).ToListAsync(ct);
        var emailStatus = await db.EmailLogs.GroupBy(e => e.Status).Select(g => new { g.Key, Count = g.Count() }).ToListAsync(ct);

        return new AdminDashboardDto(
            await db.Users.CountAsync(u => hrIds.Contains(u.Id) && !u.IsDeleted, ct),
            await db.Users.CountAsync(u => hrIds.Contains(u.Id) && !u.IsDeleted && u.IsActive, ct),
            await db.Users.CountAsync(u => candidateIds.Contains(u.Id) && !u.IsDeleted, ct),
            await db.Jobs.CountAsync(j => j.Status == JobStatus.Published, ct),
            await db.Applications.CountAsync(a => !Closed.Contains(a.Stage), ct),
            await db.HiringRequests.CountAsync(h => h.Status == HiringRequestStatus.InReview, ct),
            await db.ApplicationStageHistory.CountAsync(h => h.ToStage == ApplicationStage.Hired && h.ChangedAt >= since90, ct),
            await StageCountsAsync(db.Applications, ct),
            Enum.GetValues<HiringRequestStatus>().Select(s => new ChartPoint(s.ToString(), hrStatus.FirstOrDefault(x => x.Key == s)?.Count ?? 0)).ToList(),
            await MonthlyApplicationsAsync(db.Applications, ct),
            Enum.GetValues<EmailStatus>().Select(s => new ChartPoint(s.ToString(), emailStatus.FirstOrDefault(x => x.Key == s)?.Count ?? 0)).ToList(),
            await db.AuditLogs.AsNoTracking().OrderByDescending(a => a.Id).Take(8)
                .Select(a => new AuditLogDto(a.Id, a.UserId, a.UserEmail, a.Action, a.EntityType, a.EntityId, a.Details, a.IpAddress, a.CreatedAt))
                .ToListAsync(ct));
    }

    public async Task<HrDashboardDto> HrAsync(CancellationToken ct)
    {
        var me = current.Id;
        var now = DateTime.UtcNow;
        var myPermissions = Permissions.All.Where(current.HasPermission).ToList();

        var awaitingReview = await db.HiringRequests.CountAsync(h => h.Status == HiringRequestStatus.InReview
            && h.CreatedById != me && h.CurrentStage != null && myPermissions.Contains(h.CurrentStage.RequiredPermission), ct);

        var pendingEvaluations = await db.Interviews.CountAsync(i => i.Status != InterviewStatus.Cancelled
            && i.ScheduledStartUtc <= now
            && i.Interviewers.Any(x => x.InterviewerId == me)
            && !i.Evaluations.Any(e => e.InterviewerId == me), ct);

        // Time to hire: from application to the first "Hired" transition, for hires in the last 180 days.
        var hires = await db.ApplicationStageHistory.Where(h => h.ToStage == ApplicationStage.Hired && h.ChangedAt >= now.AddDays(-180))
            .Join(db.Applications, h => h.ApplicationId, a => a.Id, (h, a) => new { h.ChangedAt, a.AppliedAt }).ToListAsync(ct);
        double? avgDays = hires.Count == 0 ? null : Math.Round(hires.Average(h => (h.ChangedAt - h.AppliedAt).TotalDays), 1);

        var perJob = await db.Jobs.Where(j => j.Status == JobStatus.Published)
            .Select(j => new { j.Title, Count = j.Applications.Count(a => !Closed.Contains(a.Stage)) })
            .OrderByDescending(x => x.Count).Take(6).ToListAsync(ct);

        var upcoming = await interviews.ListAsync(new InterviewQuery { Upcoming = true, PageSize = 5 }, ct);
        var recent = await applications.ListAsync(new ApplicationQuery { PageSize = 6, Desc = true }, ct);

        return new HrDashboardDto(
            await db.Jobs.CountAsync(j => j.Status == JobStatus.Published, ct),
            await db.Applications.CountAsync(a => a.AppliedAt >= now.AddDays(-7), ct),
            await db.Applications.CountAsync(a => !Closed.Contains(a.Stage), ct),
            upcoming.TotalCount,
            awaitingReview,
            pendingEvaluations,
            await db.Offers.CountAsync(o => o.Status == OfferStatus.Sent, ct),
            avgDays,
            await StageCountsAsync(db.Applications.Where(a => !Closed.Contains(a.Stage)), ct),
            perJob.Select(x => new ChartPoint(x.Title, x.Count)).ToList(),
            await MonthlyApplicationsAsync(db.Applications, ct),
            upcoming.Items, recent.Items);
    }

    public async Task<CandidateDashboardDto> CandidateAsync(CancellationToken ct)
    {
        var me = current.Id;
        var now = DateTime.UtcNow;
        var profile = await candidates.GetProfileAsync(me, ct);
        var mine = db.Applications.Where(a => a.CandidateId == me);

        var recent = await applications.MineAsync(new PageQuery { PageSize = 4 }, ct);
        var upcoming = (await interviews.MineAsync(ct))
            .Where(i => i.Status == InterviewStatus.Scheduled && i.ScheduledStartUtc >= now.AddHours(-2)).Take(5).ToList();

        // Recommended: open vacancies the candidate has not applied to, ranked by skill overlap with the profile.
        var mySkills = await db.CandidateSkills.Where(s => s.CandidateId == me).Select(s => s.Name).ToListAsync(ct);
        var open = db.Jobs.AsNoTracking().Where(j => j.Status == JobStatus.Published
                                                     && (j.ApplicationDeadline == null || j.ApplicationDeadline > now)
                                                     && !j.Applications.Any(a => a.CandidateId == me))
            .OrderByDescending(j => j.Skills.Count(s => mySkills.Contains(s.Name)))
            .ThenByDescending(j => j.PublishedAt)
            .Take(4);
        var recommended = await JobService.ToSummaries(open, db, me, now).ToListAsync(ct);

        return new CandidateDashboardDto(
            profile.CompletionPercent, profile.MissingSections, profile.CurrentCv != null,
            await mine.CountAsync(ct),
            await mine.CountAsync(a => !Closed.Contains(a.Stage), ct),
            await mine.CountAsync(a => a.Offer != null && a.Offer.Status == OfferStatus.Sent && a.Stage == ApplicationStage.Offer, ct),
            await db.Notifications.CountAsync(n => n.RecipientId == me && !n.IsRead, ct),
            await db.TrainingPlans.CountAsync(p => p.Application != null && p.Application.CandidateId == me
                                                   && (p.Status == TrainingPlanStatus.Planned || p.Status == TrainingPlanStatus.InProgress), ct),
            upcoming, recent.Items, recommended);
    }
}
