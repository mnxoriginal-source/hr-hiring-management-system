using HRHiringSystemAPI.Data;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HRHiringSystemAPI.Services;

/// <summary>
/// Applications and the recruitment pipeline. The candidate is ALWAYS taken from the JWT.
/// Every stage change is validated against the vacancy's pipeline and recorded in the timeline.
/// </summary>
public class ApplicationService(
    AppDbContext db,
    ICurrentUser current,
    IAuditService audit,
    INotificationService notifications,
    ScreeningService screening,
    CandidateService candidates,
    ILogger<ApplicationService> logger)
{
    // ------------------------------------------------------------ candidate side

    public async Task<MyApplicationDto> ApplyAsync(ApplyRequest req, CancellationToken ct)
    {
        var me = current.Id;
        var now = DateTime.UtcNow;
        var job = await db.Jobs.AsNoTracking().FirstOrDefaultAsync(j => j.Id == req.JobId, ct);
        if (job == null || job.Status != JobStatus.Published) throw ApiException.NotFound("Job");
        if (job.ApplicationDeadline != null && job.ApplicationDeadline <= now)
            throw ApiException.Conflict("The application deadline for this vacancy has passed.", "job_closed");
        if (await db.Applications.AnyAsync(a => a.JobId == job.Id && a.CandidateId == me, ct))
            throw ApiException.Conflict("You have already applied for this vacancy.", "already_applied");

        int? cvId = null;
        if (req.CvDocumentId != null)
        {
            if (!await db.CvDocuments.AnyAsync(c => c.Id == req.CvDocumentId && c.CandidateId == me && !c.IsDeleted, ct))
                throw ApiException.Validation("cvDocumentId", "CV not found.");
            cvId = req.CvDocumentId;
        }
        else
        {
            cvId = await db.CvDocuments.Where(c => c.CandidateId == me && c.IsCurrent && !c.IsDeleted)
                .Select(c => (int?)c.Id).FirstOrDefaultAsync(ct);
        }

        var app = new Application
        {
            JobId = job.Id, CandidateId = me, CvDocumentId = cvId, CoverLetter = req.CoverLetter.TrimToNull(),
            Stage = ApplicationStage.Applied, AppliedAt = now, StageChangedAt = now
        };
        app.History.Add(new ApplicationStageHistory { FromStage = null, ToStage = ApplicationStage.Applied, ChangedById = me, ChangedAt = now });
        db.Applications.Add(app);

        var candidateName = await db.Users.Where(u => u.Id == me).Select(u => u.FullName).FirstAsync(ct);
        await notifications.NotifyAsync(me, NotificationType.Application, "Application submitted",
            $"Your application for \"{job.Title}\" was received. You can follow its progress in My Applications.",
            "/candidate/applications", true, ct);
        await notifications.NotifyAsync(job.CreatedById, NotificationType.Application, "New application",
            $"{candidateName} applied for \"{job.Title}\".", "/hr/applications", false, ct);
        audit.Log("application.submitted", nameof(Application), null, $"job={job.Id}");
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException ex) when (ex.InnerException?.Message.Contains("IX_Applications_JobId_CandidateId") == true)
        {
            throw ApiException.Conflict("You have already applied for this vacancy.", "already_applied"); // concurrent double submit
        }

        await TryAutoScreenAsync(app.Id, ct);
        return await GetMineAsync(app.Id, ct);
    }

    public async Task<MyApplicationDto> AttachCvAsync(int id, int cvId, CancellationToken ct)
    {
        var me = current.Id;
        var app = await db.Applications.FirstOrDefaultAsync(a => a.Id == id && a.CandidateId == me, ct) ?? throw ApiException.NotFound("Application");
        if (app.Stage is not (ApplicationStage.Applied or ApplicationStage.InitialScreening or ApplicationStage.UnderReview))
            throw ApiException.Conflict("The CV can no longer be changed for this application.", "invalid_state");
        if (!await db.CvDocuments.AnyAsync(c => c.Id == cvId && c.CandidateId == me && !c.IsDeleted, ct))
            throw ApiException.Validation("cvDocumentId", "CV not found.");
        app.CvDocumentId = cvId;
        app.UpdatedAt = DateTime.UtcNow;
        audit.Log("application.cv_attached", nameof(Application), id, $"cv={cvId}");
        await db.SaveChangesAsync(ct);
        await TryAutoScreenAsync(id, ct);
        return await GetMineAsync(id, ct);
    }

    public async Task<MyApplicationDto> WithdrawAsync(int id, string? reason, CancellationToken ct)
    {
        var me = current.Id;
        var app = await db.Applications.Include(a => a.Job).Include(a => a.Interviews)
                      .FirstOrDefaultAsync(a => a.Id == id && a.CandidateId == me, ct) ?? throw ApiException.NotFound("Application");
        if (PipelineRules.IsTerminal(app.Stage))
            throw ApiException.Conflict("This application is already closed.", "invalid_state");

        Record(app, ApplicationStage.Withdrawn, me, null, reason.TrimToNull() ?? "Withdrawn by candidate", null);
        foreach (var interview in app.Interviews.Where(i => i.Status == InterviewStatus.Scheduled))
        {
            interview.Status = InterviewStatus.Cancelled;
            interview.CancelReason = "Candidate withdrew the application";
            interview.UpdatedAt = DateTime.UtcNow;
        }
        await notifications.NotifyAsync(app.Job!.CreatedById, NotificationType.Application, "Application withdrawn",
            $"A candidate withdrew their application for \"{app.Job.Title}\".", $"/hr/applications/{id}", false, ct);
        audit.Log("application.withdrawn", nameof(Application), id);
        await db.SaveChangesAsync(ct);
        return await GetMineAsync(id, ct);
    }

    public async Task<PagedResult<MyApplicationDto>> MineAsync(PageQuery q, CancellationToken ct)
    {
        var me = current.Id;
        var ids = await db.Applications.AsNoTracking().Where(a => a.CandidateId == me)
            .OrderByDescending(a => a.StageChangedAt).Select(a => a.Id).ToPagedAsync(q, ct);
        var items = new List<MyApplicationDto>();
        foreach (var id in ids.Items) items.Add(await GetMineAsync(id, ct));
        return new PagedResult<MyApplicationDto>(items, ids.Page, ids.PageSize, ids.TotalCount);
    }

    /// <summary>Candidate-safe view (no internal notes, no scores, no interviewer data).</summary>
    public async Task<MyApplicationDto> GetMineAsync(int id, CancellationToken ct)
    {
        var me = current.Id;
        var a = await db.Applications.AsNoTracking()
            .Include(x => x.Job).ThenInclude(j => j!.Department)
            .Include(x => x.CvDocument).Include(x => x.Offer).Include(x => x.History)
            .Include(x => x.Interviews)
            .AsSplitQuery()
            .FirstOrDefaultAsync(x => x.Id == id && x.CandidateId == me, ct) ?? throw ApiException.NotFound("Application");

        var timeline = new List<PublicTimelineDto>();
        foreach (var h in a.History.OrderBy(h => h.ChangedAt))
        {
            var label = PipelineRules.PublicLabel(h.ToStage);
            if (timeline.Count > 0 && timeline[^1].Label == label && h.CandidateMessage == null) continue;
            timeline.Add(new PublicTimelineDto(label, h.ChangedAt, h.CandidateMessage));
        }
        var step = a.Stage switch
        {
            ApplicationStage.Applied => 0,
            <= ApplicationStage.Shortlisted => 1,
            <= ApplicationStage.FinalEvaluation => 2,
            _ => 3
        };
        var closed = PipelineRules.IsTerminal(a.Stage);
        return new MyApplicationDto(a.Id, a.JobId, a.Job!.Title, a.Job.Department!.Name, a.Job.Location,
            PipelineRules.PublicLabel(a.Stage), step, closed, !closed,
            a.Stage is ApplicationStage.Applied or ApplicationStage.InitialScreening or ApplicationStage.UnderReview,
            a.AppliedAt, a.UpdatedAt is { } u && u > a.StageChangedAt ? u : a.StageChangedAt,
            a.CvDocument is { IsDeleted: false } cv ? CandidateService.ToDto(cv) : null,
            a.Offer == null ? null : ToDto(a.Offer), timeline,
            a.Interviews.OrderBy(i => i.ScheduledStartUtc).Select(i => InterviewService.ToCandidateDto(i, a.Job.Title)).ToList());
    }

    public async Task<MyApplicationDto> RespondToOfferAsync(int id, OfferResponseRequest req, CancellationToken ct)
    {
        var me = current.Id;
        var app = await db.Applications.Include(a => a.Offer).Include(a => a.Job)
                      .FirstOrDefaultAsync(a => a.Id == id && a.CandidateId == me, ct) ?? throw ApiException.NotFound("Application");
        if (app.Offer == null || app.Offer.Status != OfferStatus.Sent || app.Stage != ApplicationStage.Offer)
            throw ApiException.Conflict("There is no open offer to respond to.", "invalid_state");
        app.Offer.Status = req.Accept ? OfferStatus.Accepted : OfferStatus.Declined;
        app.Offer.RespondedAt = DateTime.UtcNow;
        app.Offer.CandidateResponseNote = req.Note.TrimToNull();
        app.UpdatedAt = DateTime.UtcNow;
        await notifications.NotifyManyAsync([app.Job!.CreatedById, app.Offer.CreatedById], NotificationType.Decision,
            req.Accept ? "Offer accepted" : "Offer declined",
            $"The candidate {(req.Accept ? "accepted" : "declined")} the offer for \"{app.Job.Title}\".", $"/hr/applications/{id}", true, ct);
        audit.Log(req.Accept ? "offer.accepted" : "offer.declined", nameof(Application), id);
        await db.SaveChangesAsync(ct);
        return await GetMineAsync(id, ct);
    }

    // ------------------------------------------------------------ HR side

    public async Task<PagedResult<ApplicationListItemDto>> ListAsync(ApplicationQuery q, CancellationToken ct)
    {
        var query = db.Applications.AsNoTracking();
        if (q.JobId != null) query = query.Where(a => a.JobId == q.JobId);
        if (q.Stage != null) query = query.Where(a => a.Stage == q.Stage);
        if (q.DepartmentId != null) query = query.Where(a => a.Job!.DepartmentId == q.DepartmentId);
        if (q.Search.TrimToNull() is { } s)
            query = query.Where(a => a.Candidate!.FullName.Contains(s) || a.Candidate.Email!.Contains(s) || a.Job!.Title.Contains(s));

        // Sort on entity columns BEFORE projecting: EF cannot translate ordering by record-constructor members.
        query = (q.SortBy?.ToLowerInvariant()) switch
        {
            "score" => q.Desc
                ? query.OrderByDescending(a => a.Screenings.OrderByDescending(x => x.CreatedAt).Select(x => (decimal?)x.OverallScore).FirstOrDefault())
                : query.OrderBy(a => a.Screenings.OrderByDescending(x => x.CreatedAt).Select(x => (decimal?)x.OverallScore).FirstOrDefault()),
            "name" => q.Desc ? query.OrderByDescending(a => a.Candidate!.FullName) : query.OrderBy(a => a.Candidate!.FullName),
            "updated" => q.Desc ? query.OrderByDescending(a => a.StageChangedAt) : query.OrderBy(a => a.StageChangedAt),
            _ => q.Desc ? query.OrderByDescending(a => a.AppliedAt) : query.OrderBy(a => a.AppliedAt)
        };
        var projected = query.Select(a => new ApplicationListItemDto(a.Id, a.JobId, a.Job!.Title, a.Job.Department!.Name,
            a.CandidateId, a.Candidate!.FullName, a.Candidate.Email ?? "", a.Stage, a.AppliedAt, a.StageChangedAt,
            a.Screenings.OrderByDescending(x => x.CreatedAt).Select(x => (decimal?)x.OverallScore).FirstOrDefault(),
            a.CvDocumentId != null));
        return await projected.ToPagedAsync(q, ct);
    }

    public async Task<ApplicationDetailDto> GetDetailAsync(int id, CancellationToken ct)
    {
        var a = await db.Applications.AsNoTracking()
            .Include(x => x.Job).ThenInclude(j => j!.Department)
            .Include(x => x.CvDocument).Include(x => x.Offer)
            .Include(x => x.History).ThenInclude(h => h.ChangedBy)
            .AsSplitQuery()
            .FirstOrDefaultAsync(x => x.Id == id, ct) ?? throw ApiException.NotFound("Application");

        var profile = await candidates.GetProfileAsync(a.CandidateId, ct);
        var latest = (await screening.HistoryAsync(id, ct)).FirstOrDefault();
        var interviews = await InterviewService.QueryDtos(db.Interviews.AsNoTracking().Where(i => i.ApplicationId == id).OrderBy(i => i.ScheduledStartUtc), current.Id)
            .ToListAsync(ct);
        var enabled = PipelineRules.Parse(a.Job!.PipelineStages);

        audit.Log("application.viewed", nameof(Application), id);
        await db.SaveChangesAsync(ct);

        return new ApplicationDetailDto(a.Id, a.JobId, a.Job.Title, a.Job.Department!.Name, a.Job.Status, profile, a.Stage,
            a.AppliedAt, a.StageChangedAt, a.CoverLetter,
            a.CvDocument is { IsDeleted: false } cv ? CandidateService.ToDto(cv) : null,
            latest,
            a.History.OrderBy(h => h.ChangedAt).Select(h => new HistoryDto(h.Id, h.FromStage, h.ToStage,
                h.ChangedBy?.FullName, h.ChangedAt, h.InternalNote, h.Reason, h.CandidateMessage)).ToList(),
            interviews, a.Offer == null ? null : ToDto(a.Offer), enabled, AllowedTransitions(a.Stage, enabled, a.Offer));
    }

    public static List<ApplicationStage> AllowedTransitions(ApplicationStage current, List<ApplicationStage> enabled, Offer? offer)
    {
        if (PipelineRules.IsTerminal(current)) return [];
        var result = enabled.Where(s => s != current && !PipelineRules.IsTerminal(s) && s != ApplicationStage.Offer).ToList();
        var offerEnabled = enabled.Contains(ApplicationStage.Offer);
        if (current == ApplicationStage.Offer) result = result.Where(s => s < ApplicationStage.Offer).ToList();
        var canHire = offerEnabled
            ? current == ApplicationStage.Offer && offer?.Status == OfferStatus.Accepted
            : current >= ApplicationStage.Shortlisted;
        if (canHire) result.Add(ApplicationStage.Hired);
        result.Add(ApplicationStage.Rejected);
        return result;
    }

    public async Task<ApplicationDetailDto> MoveStageAsync(int id, MoveStageRequest req, CancellationToken ct)
    {
        var app = await db.Applications.Include(a => a.Job).Include(a => a.Offer).FirstOrDefaultAsync(a => a.Id == id, ct)
                  ?? throw ApiException.NotFound("Application");
        var enabled = PipelineRules.Parse(app.Job!.PipelineStages);
        if (PipelineRules.IsTerminal(app.Stage))
            throw ApiException.Conflict($"The application is already {app.Stage} and cannot be moved.", "invalid_transition");
        if (req.ToStage == ApplicationStage.Offer)
            throw ApiException.Conflict("Use \"Send offer\" to move a candidate to the Offer stage.", "use_offer_endpoint");
        if (req.ToStage == ApplicationStage.Withdrawn)
            throw ApiException.Conflict("Only the candidate can withdraw an application.", "invalid_transition");
        if (!AllowedTransitions(app.Stage, enabled, app.Offer).Contains(req.ToStage))
        {
            var why = req.ToStage == ApplicationStage.Hired && enabled.Contains(ApplicationStage.Offer)
                ? "A candidate can be marked Hired only after accepting an offer."
                : !enabled.Contains(req.ToStage) ? $"{req.ToStage} is not part of this vacancy's pipeline."
                : $"Cannot move from {app.Stage} to {req.ToStage}.";
            throw ApiException.Conflict(why, "invalid_transition");
        }
        if (req.ToStage == ApplicationStage.Rejected && string.IsNullOrWhiteSpace(req.Reason))
            throw ApiException.Validation("reason", "A rejection reason is required.");
        if (req.ToStage < app.Stage && string.IsNullOrWhiteSpace(req.InternalNote) && string.IsNullOrWhiteSpace(req.Reason))
            throw ApiException.Validation("internalNote", "Explain why the application is moved back to an earlier stage.");

        await ChangeStageAsync(app, req.ToStage, req.InternalNote, req.Reason, req.CandidateMessage, ct);
        await db.SaveChangesAsync(ct);
        return await GetDetailAsync(id, ct);
    }

    /// <summary>Core transition used by HR moves, offers and interview scheduling. Caller saves.</summary>
    public async Task ChangeStageAsync(Application app, ApplicationStage to, string? note, string? reason, string? candidateMessage, CancellationToken ct)
    {
        var from = app.Stage;
        Record(app, to, current.Id, note, reason, candidateMessage);
        audit.Log("application.stage_changed", nameof(Application), app.Id, $"{from} -> {to}");

        var job = app.Job ?? await db.Jobs.FirstAsync(j => j.Id == app.JobId, ct);
        var link = $"/candidate/applications/{app.Id}";
        var message = candidateMessage.TrimToNull();
        switch (to)
        {
            case ApplicationStage.Hired:
                await notifications.NotifyAsync(app.CandidateId, NotificationType.Decision, "Congratulations — you're hired!",
                    $"You have been hired for \"{job.Title}\". {message}".Trim(), link, true, ct);
                var hired = await db.Applications.CountAsync(a => a.JobId == job.Id && a.Stage == ApplicationStage.Hired, ct) + 1;
                if (hired >= job.Openings && job.Status == JobStatus.Published)
                {
                    job.Status = JobStatus.Closed;
                    job.ClosedAt = DateTime.UtcNow;
                    audit.Log("job.auto_closed_filled", nameof(Job), job.Id, $"hired={hired}");
                    await notifications.NotifyAsync(job.CreatedById, NotificationType.System, "Vacancy filled",
                        $"All {job.Openings} opening(s) of \"{job.Title}\" are filled; the vacancy was closed automatically.", $"/hr/jobs/{job.Id}", false, ct);
                }
                break;
            case ApplicationStage.Rejected:
                await notifications.NotifyAsync(app.CandidateId, NotificationType.Decision, "Application update",
                    $"Thank you for your interest in \"{job.Title}\". After careful review we will not be moving forward with your application. {message}".Trim(),
                    link, true, ct);
                break;
            default:
                if (PipelineRules.PublicLabel(from) != PipelineRules.PublicLabel(to) || message != null)
                    await notifications.NotifyAsync(app.CandidateId, NotificationType.Application, "Application status updated",
                        $"Your application for \"{job.Title}\" is now: {PipelineRules.PublicLabel(to)}. {message}".Trim(), link, true, ct);
                break;
        }
    }

    private void Record(Application app, ApplicationStage to, int? by, string? note, string? reason, string? candidateMessage)
    {
        var now = DateTime.UtcNow;
        db.ApplicationStageHistory.Add(new ApplicationStageHistory
        {
            ApplicationId = app.Id, FromStage = app.Stage, ToStage = to, ChangedById = by, ChangedAt = now,
            InternalNote = note.TrimToNull(), Reason = reason.TrimToNull(), CandidateMessage = candidateMessage.TrimToNull()
        });
        app.Stage = to;
        app.StageChangedAt = now;
        app.UpdatedAt = now;
    }

    public async Task<ApplicationDetailDto> SendOfferAsync(int id, CreateOfferRequest req, CancellationToken ct)
    {
        var app = await db.Applications.Include(a => a.Job).Include(a => a.Offer).FirstOrDefaultAsync(a => a.Id == id, ct)
                  ?? throw ApiException.NotFound("Application");
        var enabled = PipelineRules.Parse(app.Job!.PipelineStages);
        if (!enabled.Contains(ApplicationStage.Offer))
            throw ApiException.Conflict("The Offer stage is disabled for this vacancy.", "invalid_transition");
        if (PipelineRules.IsTerminal(app.Stage) || app.Stage < ApplicationStage.Shortlisted || app.Stage == ApplicationStage.Offer)
            throw ApiException.Conflict("An offer can be sent to shortlisted or interviewed candidates only.", "invalid_transition");
        if (req.SalaryAmount != null && string.IsNullOrWhiteSpace(req.Currency))
            throw ApiException.Validation("currency", "Currency is required with a salary.");

        var offer = app.Offer;
        if (offer == null) db.Offers.Add(offer = new Offer { ApplicationId = app.Id });
        else if (offer.Status is OfferStatus.Sent or OfferStatus.Accepted)
            throw ApiException.Conflict("An active offer already exists.", "offer_exists");
        offer.SalaryAmount = req.SalaryAmount;
        offer.Currency = req.Currency.TrimToNull()?.ToUpperInvariant();
        offer.StartDate = req.StartDate;
        offer.Message = req.Message.TrimToNull();
        offer.Status = OfferStatus.Sent;
        offer.CreatedById = current.Id;
        offer.CreatedAt = DateTime.UtcNow;
        offer.RespondedAt = null;
        offer.CandidateResponseNote = null;

        await ChangeStageAsync(app, ApplicationStage.Offer, "Offer sent", null,
            "You have received a job offer. Open the application to review and respond.", ct);
        audit.Log("offer.sent", nameof(Application), id);
        await db.SaveChangesAsync(ct);
        return await GetDetailAsync(id, ct);
    }

    private async Task TryAutoScreenAsync(int applicationId, CancellationToken ct)
    {
        try { await screening.RunAsync(applicationId, system: true, ct); }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            // Screening is advisory; a failure must never block the application itself.
            logger.LogWarning(ex, "Automatic screening failed for application {Id}", applicationId);
            db.ChangeTracker.Clear();
        }
    }

    public static OfferDto ToDto(Offer o) =>
        new(o.Id, o.SalaryAmount, o.Currency, o.StartDate, o.Message, o.Status, o.CreatedAt, o.RespondedAt, o.CandidateResponseNote);
}
