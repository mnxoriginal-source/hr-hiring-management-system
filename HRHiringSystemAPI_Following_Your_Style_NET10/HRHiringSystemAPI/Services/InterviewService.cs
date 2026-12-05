using HRHiringSystemAPI.Data;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HRHiringSystemAPI.Services;

/// <summary>
/// Interview scheduling and structured evaluation. Only interviewers assigned to an interview
/// can submit its scorecard. Candidates only ever receive <see cref="CandidateInterviewDto"/>.
/// </summary>
public class InterviewService(
    AppDbContext db, ICurrentUser current, IAuditService audit, INotificationService notifications,
    ApplicationService applications)
{
    public static IQueryable<InterviewDto> QueryDtos(IQueryable<Interview> q, int me) => q.Select(i => new InterviewDto(
        i.Id, i.ApplicationId, i.Application!.JobId, i.Application.Job!.Title, i.Application.CandidateId,
        i.Application.Candidate!.FullName, i.Type, i.Round, i.ScheduledStartUtc, i.DurationMinutes, i.TimeZoneId, i.Mode,
        i.MeetingLink, i.Location, i.Instructions, i.InternalNotes, i.Status, i.RescheduleCount, i.CancelReason,
        i.Interviewers.Select(x => new InterviewerDto(x.InterviewerId, x.Interviewer!.FullName,
            i.Evaluations.Any(e => e.InterviewerId == x.InterviewerId))).ToList(),
        i.Evaluations.OrderBy(e => e.SubmittedAt).Select(e => new EvaluationDto(e.Id, e.InterviewerId, e.Interviewer!.FullName,
            e.TechnicalScore, e.CommunicationScore, e.ProblemSolvingScore, e.ExperienceScore, e.JobSuitabilityScore,
            e.OverallScore, e.Recommendation, e.Strengths, e.Concerns, e.Comments, e.SubmittedAt)).ToList(),
        i.Status != InterviewStatus.Cancelled && i.Interviewers.Any(x => x.InterviewerId == me),
        i.Evaluations.Any() ? i.Evaluations.Average(e => e.OverallScore) : null));

    public static CandidateInterviewDto ToCandidateDto(Interview i, string jobTitle) => new(
        i.Id, i.ApplicationId, jobTitle, i.Type, i.Round, i.ScheduledStartUtc, i.DurationMinutes, i.TimeZoneId, i.Mode,
        i.Mode == InterviewMode.Online && i.Status == InterviewStatus.Scheduled ? i.MeetingLink : null,
        i.Location, i.Instructions, i.Status);

    public async Task<PagedResult<InterviewDto>> ListAsync(InterviewQuery q, CancellationToken ct)
    {
        var me = current.Id;
        var now = DateTime.UtcNow;
        var query = db.Interviews.AsNoTracking();
        if (q.AssignedToMe) query = query.Where(i => i.Interviewers.Any(x => x.InterviewerId == me));
        if (q.ApplicationId != null) query = query.Where(i => i.ApplicationId == q.ApplicationId);
        if (q.Status != null) query = query.Where(i => i.Status == q.Status);
        if (q.Upcoming == true) query = query.Where(i => i.Status == InterviewStatus.Scheduled && i.ScheduledStartUtc >= now.AddHours(-2));
        if (q.Upcoming == false) query = query.Where(i => i.ScheduledStartUtc < now);
        if (q.From != null) query = query.Where(i => i.ScheduledStartUtc >= q.From);
        if (q.To != null) query = query.Where(i => i.ScheduledStartUtc <= q.To);
        if (q.Search.TrimToNull() is { } s)
            query = query.Where(i => i.Application!.Candidate!.FullName.Contains(s) || i.Application.Job!.Title.Contains(s));
        query = q.Upcoming == true || !q.Desc ? query.OrderBy(i => i.ScheduledStartUtc) : query.OrderByDescending(i => i.ScheduledStartUtc);
        return await QueryDtos(query, me).ToPagedAsync(q, ct);
    }

    public async Task<InterviewDto> GetAsync(int id, CancellationToken ct) =>
        await QueryDtos(db.Interviews.AsNoTracking().Where(i => i.Id == id), current.Id).FirstOrDefaultAsync(ct)
        ?? throw ApiException.NotFound("Interview");

    public async Task<List<CandidateInterviewDto>> MineAsync(CancellationToken ct)
    {
        var me = current.Id;
        var rows = await db.Interviews.AsNoTracking().Include(i => i.Application).ThenInclude(a => a!.Job)
            .Where(i => i.Application!.CandidateId == me).OrderBy(i => i.ScheduledStartUtc).ToListAsync(ct);
        return rows.Select(i => ToCandidateDto(i, i.Application!.Job!.Title)).ToList();
    }

    public async Task<InterviewDto> ScheduleAsync(ScheduleInterviewRequest req, CancellationToken ct)
    {
        var app = await db.Applications.Include(a => a.Job).Include(a => a.Offer)
                      .FirstOrDefaultAsync(a => a.Id == req.ApplicationId, ct) ?? throw ApiException.NotFound("Application");
        if (PipelineRules.IsTerminal(app.Stage))
            throw ApiException.Conflict("Interviews cannot be scheduled for a closed application.", "invalid_state");
        ValidateSlot(req.ScheduledStartUtc, req.TimeZoneId, req.Mode, req.MeetingLink, req.Location);
        var interviewerIds = req.InterviewerIds.Distinct().ToList();
        await ValidateInterviewersAsync(interviewerIds, ct);

        var interview = new Interview
        {
            ApplicationId = app.Id, Type = req.Type, Round = req.Round,
            ScheduledStartUtc = DateTime.SpecifyKind(req.ScheduledStartUtc, DateTimeKind.Utc),
            DurationMinutes = req.DurationMinutes, TimeZoneId = req.TimeZoneId.Trim(), Mode = req.Mode,
            MeetingLink = req.MeetingLink.TrimToNull(), Location = req.Location.TrimToNull(),
            Instructions = req.Instructions.TrimToNull(), InternalNotes = req.InternalNotes.TrimToNull(),
            CreatedById = current.Id
        };
        foreach (var iid in interviewerIds) interview.Interviewers.Add(new InterviewInterviewer { InterviewerId = iid });
        db.Interviews.Add(interview);

        if (req.MoveApplicationStage && PipelineRules.StageForInterview(req.Type) is { } target)
        {
            var enabled = PipelineRules.Parse(app.Job!.PipelineStages);
            if (enabled.Contains(target) && target > app.Stage && app.Stage < ApplicationStage.Offer)
                await applications.ChangeStageAsync(app, target, $"{req.Type} interview scheduled", null, null, ct);
        }

        var when = FormatWhen(interview);
        await notifications.NotifyAsync(app.CandidateId, NotificationType.Interview, "Interview scheduled",
            $"Your {Describe(interview)} for \"{app.Job!.Title}\" is scheduled on {when}.", $"/candidate/applications/{app.Id}", true, ct);
        await notifications.NotifyManyAsync(interviewerIds, NotificationType.Interview, "You were assigned an interview",
            $"{Describe(interview)} for \"{app.Job.Title}\" on {when}.", "/hr/interviews", true, ct);
        await db.SaveChangesAsync(ct);
        audit.Log("interview.scheduled", nameof(Interview), interview.Id, $"application={app.Id}; at={interview.ScheduledStartUtc:o}");
        await db.SaveChangesAsync(ct);
        return await GetAsync(interview.Id, ct);
    }

    public async Task<InterviewDto> RescheduleAsync(int id, RescheduleInterviewRequest req, CancellationToken ct)
    {
        var i = await Load(id, ct);
        if (i.Status != InterviewStatus.Scheduled)
            throw ApiException.Conflict("Only scheduled interviews can be rescheduled.", "invalid_state");
        var tz = req.TimeZoneId.TrimToNull() ?? i.TimeZoneId;
        var link = req.MeetingLink.TrimToNull() ?? i.MeetingLink;
        var location = req.Location.TrimToNull() ?? i.Location;
        ValidateSlot(req.ScheduledStartUtc, tz, i.Mode, link, location);

        i.ScheduledStartUtc = DateTime.SpecifyKind(req.ScheduledStartUtc, DateTimeKind.Utc);
        i.DurationMinutes = req.DurationMinutes;
        i.TimeZoneId = tz;
        i.MeetingLink = link;
        i.Location = location;
        i.RescheduleCount++;
        i.UpdatedAt = DateTime.UtcNow;

        var when = FormatWhen(i);
        var title = i.Application!.Job!.Title;
        await notifications.NotifyAsync(i.Application.CandidateId, NotificationType.Interview, "Interview rescheduled",
            $"Your {Describe(i)} for \"{title}\" was moved to {when}.", $"/candidate/applications/{i.ApplicationId}", true, ct);
        await notifications.NotifyManyAsync(i.Interviewers.Select(x => x.InterviewerId), NotificationType.Interview, "Interview rescheduled",
            $"{Describe(i)} for \"{title}\" was moved to {when}.", "/hr/interviews", true, ct);
        audit.Log("interview.rescheduled", nameof(Interview), id, req.Reason);
        await db.SaveChangesAsync(ct);
        return await GetAsync(id, ct);
    }

    public async Task<InterviewDto> CancelAsync(int id, string reason, CancellationToken ct)
    {
        var i = await Load(id, ct);
        if (i.Status != InterviewStatus.Scheduled)
            throw ApiException.Conflict("Only scheduled interviews can be cancelled.", "invalid_state");
        i.Status = InterviewStatus.Cancelled;
        i.CancelReason = reason.Trim();
        i.UpdatedAt = DateTime.UtcNow;
        var title = i.Application!.Job!.Title;
        await notifications.NotifyAsync(i.Application.CandidateId, NotificationType.Interview, "Interview cancelled",
            $"Your {Describe(i)} for \"{title}\" on {FormatWhen(i)} was cancelled. We will contact you about next steps.",
            $"/candidate/applications/{i.ApplicationId}", true, ct);
        await notifications.NotifyManyAsync(i.Interviewers.Select(x => x.InterviewerId), NotificationType.Interview, "Interview cancelled",
            $"{Describe(i)} for \"{title}\" on {FormatWhen(i)} was cancelled.", "/hr/interviews", true, ct);
        audit.Log("interview.cancelled", nameof(Interview), id, reason);
        await db.SaveChangesAsync(ct);
        return await GetAsync(id, ct);
    }

    public async Task<InterviewDto> CompleteAsync(int id, CancellationToken ct)
    {
        var i = await Load(id, ct);
        if (i.Status != InterviewStatus.Scheduled) throw ApiException.Conflict("Only scheduled interviews can be completed.", "invalid_state");
        i.Status = InterviewStatus.Completed;
        i.UpdatedAt = DateTime.UtcNow;
        audit.Log("interview.completed", nameof(Interview), id);
        await db.SaveChangesAsync(ct);
        return await GetAsync(id, ct);
    }

    public async Task<InterviewDto> EvaluateAsync(int id, EvaluationRequest req, CancellationToken ct)
    {
        var me = current.Id;
        var i = await Load(id, ct);
        if (i.Interviewers.All(x => x.InterviewerId != me))
            throw ApiException.Forbidden("Only interviewers assigned to this interview can submit an evaluation.");
        if (i.Status == InterviewStatus.Cancelled)
            throw ApiException.Conflict("A cancelled interview cannot be evaluated.", "invalid_state");

        var evaluation = i.Evaluations.FirstOrDefault(e => e.InterviewerId == me);
        if (evaluation == null) i.Evaluations.Add(evaluation = new InterviewEvaluation { InterviewerId = me });
        else evaluation.UpdatedAt = DateTime.UtcNow;
        evaluation.TechnicalScore = req.TechnicalScore;
        evaluation.CommunicationScore = req.CommunicationScore;
        evaluation.ProblemSolvingScore = req.ProblemSolvingScore;
        evaluation.ExperienceScore = req.ExperienceScore;
        evaluation.JobSuitabilityScore = req.JobSuitabilityScore;
        evaluation.OverallScore = Math.Round((req.TechnicalScore + req.CommunicationScore + req.ProblemSolvingScore +
                                              req.ExperienceScore + req.JobSuitabilityScore) / 5m, 2);
        evaluation.Recommendation = req.Recommendation;
        evaluation.Strengths = req.Strengths.TrimToNull();
        evaluation.Concerns = req.Concerns.TrimToNull();
        evaluation.Comments = req.Comments.TrimToNull();

        if (i.Interviewers.All(x => i.Evaluations.Any(e => e.InterviewerId == x.InterviewerId)))
            i.Status = InterviewStatus.Completed;
        i.UpdatedAt = DateTime.UtcNow;

        await notifications.NotifyAsync(i.CreatedById, NotificationType.Interview, "Interview evaluation submitted",
            $"An evaluation was submitted for {Describe(i)} — \"{i.Application!.Job!.Title}\".", $"/hr/applications/{i.ApplicationId}", false, ct);
        audit.Log("interview.evaluated", nameof(Interview), id, $"overall={evaluation.OverallScore}; rec={req.Recommendation}");
        await db.SaveChangesAsync(ct);
        return await GetAsync(id, ct);
    }

    private async Task<Interview> Load(int id, CancellationToken ct) =>
        await db.Interviews.Include(i => i.Interviewers).Include(i => i.Evaluations)
            .Include(i => i.Application).ThenInclude(a => a!.Job)
            .FirstOrDefaultAsync(i => i.Id == id, ct) ?? throw ApiException.NotFound("Interview");

    private async Task ValidateInterviewersAsync(List<int> ids, CancellationToken ct)
    {
        var valid = await db.Users.Where(u => ids.Contains(u.Id) && u.IsActive && !u.IsDeleted &&
                                              db.UserRoles.Any(ur => ur.UserId == u.Id && db.Roles.Any(r => r.Id == ur.RoleId && r.Name == Roles.HR)))
            .Select(u => u.Id).ToListAsync(ct);
        var invalid = ids.Except(valid).ToList();
        if (invalid.Count > 0)
            throw ApiException.Validation("interviewerIds", "Interviewers must be active HR users.");
    }

    private static void ValidateSlot(DateTime startUtc, string tz, InterviewMode mode, string? link, string? location)
    {
        if (startUtc.Kind == DateTimeKind.Local) startUtc = startUtc.ToUniversalTime();
        if (startUtc <= DateTime.UtcNow.AddMinutes(5))
            throw ApiException.Validation("scheduledStartUtc", "The interview must be scheduled in the future.");
        if (startUtc > DateTime.UtcNow.AddYears(1))
            throw ApiException.Validation("scheduledStartUtc", "The interview must be within the next 12 months.");
        if (!TimeZoneInfo.TryFindSystemTimeZoneById(tz, out _))
            throw ApiException.Validation("timeZoneId", "Unknown time zone.");
        if (mode == InterviewMode.Online)
        {
            if (string.IsNullOrWhiteSpace(link) || !Uri.TryCreate(link, UriKind.Absolute, out var uri) || uri.Scheme != Uri.UriSchemeHttps)
                throw ApiException.Validation("meetingLink", "Online interviews need a valid https meeting link.");
        }
        if (mode == InterviewMode.InPerson && string.IsNullOrWhiteSpace(location))
            throw ApiException.Validation("location", "In-person interviews need a location.");
    }

    private static string Describe(Interview i) => i.Type switch
    {
        InterviewType.Hr => "HR interview",
        InterviewType.Technical => "technical interview",
        InterviewType.Manager => "manager interview",
        _ => "interview"
    } + (i.Round > 1 ? $" (round {i.Round})" : "");

    public static string FormatWhen(Interview i)
    {
        try
        {
            var tz = TimeZoneInfo.FindSystemTimeZoneById(i.TimeZoneId);
            var local = TimeZoneInfo.ConvertTimeFromUtc(DateTime.SpecifyKind(i.ScheduledStartUtc, DateTimeKind.Utc), tz);
            return $"{local:dddd, dd MMM yyyy 'at' HH:mm} ({i.TimeZoneId})";
        }
        catch { return $"{i.ScheduledStartUtc:dddd, dd MMM yyyy 'at' HH:mm} UTC"; }
    }
}
