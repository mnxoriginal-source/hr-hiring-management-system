using HRHiringSystemAPI.Data;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using HRHiringSystemAPI.Repo;
using Microsoft.EntityFrameworkCore;

namespace HRHiringSystemAPI.Services;

public class TrainingService(
    AppDbContext db, IGeneric<TrainingProgram> programs, ICurrentUser current, IAuditService audit,
    INotificationService notifications)
{
    // ------------------------------------------------------------ programs (catalog)

    public async Task<List<TrainingProgramDto>> ListProgramsAsync(bool includeInactive, CancellationToken ct) =>
        await programs.Query().AsNoTracking().Where(p => includeInactive || p.IsActive).OrderBy(p => p.Title)
            .Select(p => new TrainingProgramDto(p.Id, p.Title, p.Description, p.Provider, p.DurationHours, p.IsCertification, p.IsActive))
            .ToListAsync(ct);

    public async Task<TrainingProgramDto> SaveProgramAsync(int? id, TrainingProgramRequest req, CancellationToken ct)
    {
        TrainingProgram p;
        if (id == null) await programs.AddAsync(p = new TrainingProgram(), ct);
        else p = await programs.GetByIdAsync(id.Value, ct) ?? throw ApiException.NotFound("Training program");
        p.Title = req.Title.Trim();
        p.Description = req.Description.TrimToNull();
        p.Provider = req.Provider.TrimToNull();
        p.DurationHours = req.DurationHours;
        p.IsCertification = req.IsCertification;
        p.IsActive = req.IsActive;
        await programs.SaveChangesAsync(ct);
        audit.Log(id == null ? "training.program_created" : "training.program_updated", nameof(TrainingProgram), p.Id, p.Title);
        await programs.SaveChangesAsync(ct);
        return new TrainingProgramDto(p.Id, p.Title, p.Description, p.Provider, p.DurationHours, p.IsCertification, p.IsActive);
    }

    // ------------------------------------------------------------ plans

    private static IQueryable<TrainingPlanDto> Project(IQueryable<TrainingPlan> q) => q.Select(p => new TrainingPlanDto(
        p.Id, p.Title, p.Description, p.Objectives, p.HiringRequestId, p.HiringRequest != null ? p.HiringRequest.Title : null,
        p.ApplicationId, p.TraineeName, p.TrainerName, p.StartDate, p.EndDate, p.Status, p.Notes,
        p.Items.Count == 0 ? 0 : (int)Math.Round(100.0 * p.Items.Count(i => i.IsCompleted) / p.Items.Count),
        p.Items.OrderBy(i => i.SortOrder).Select(i => new TrainingPlanItemDto(i.Id, i.TrainingProgramId,
            i.TrainingProgram != null ? i.TrainingProgram.Title : null, i.Title, i.IsCompleted, i.CompletedAt, i.CertificateReference)).ToList(),
        p.CreatedAt));

    public async Task<PagedResult<TrainingPlanDto>> ListPlansAsync(TrainingPlanQuery q, CancellationToken ct)
    {
        var query = db.TrainingPlans.AsNoTracking();
        if (q.Status != null) query = query.Where(p => p.Status == q.Status);
        if (q.HiringRequestId != null) query = query.Where(p => p.HiringRequestId == q.HiringRequestId);
        if (q.Search.TrimToNull() is { } s) query = query.Where(p => p.Title.Contains(s) || p.TraineeName.Contains(s));
        query = q.Desc ? query.OrderByDescending(p => p.CreatedAt) : query.OrderBy(p => p.CreatedAt);
        return await Project(query).ToPagedAsync(q, ct);
    }

    public async Task<TrainingPlanDto> GetPlanAsync(int id, CancellationToken ct) =>
        await Project(db.TrainingPlans.AsNoTracking().Where(p => p.Id == id)).FirstOrDefaultAsync(ct)
        ?? throw ApiException.NotFound("Training plan");

    /// <summary>Plans assigned to the signed-in candidate (via one of their applications).</summary>
    public async Task<List<TrainingPlanDto>> MinePlansAsync(CancellationToken ct)
    {
        var me = current.Id;
        return await Project(db.TrainingPlans.AsNoTracking()
                .Where(p => p.Application != null && p.Application.CandidateId == me && p.Status != TrainingPlanStatus.Cancelled)
                .OrderByDescending(p => p.CreatedAt))
            .ToListAsync(ct);
    }

    public async Task<TrainingPlanDto> SavePlanAsync(int? id, TrainingPlanRequest req, CancellationToken ct)
    {
        if (req.StartDate != null && req.EndDate != null && req.EndDate < req.StartDate)
            throw ApiException.Validation("endDate", "The end date cannot be before the start date.");
        if (req.HiringRequestId != null && !await db.HiringRequests.AnyAsync(h => h.Id == req.HiringRequestId, ct))
            throw ApiException.Validation("hiringRequestId", "Hiring request not found.");

        string? candidateName = null;
        int? candidateId = null;
        if (req.ApplicationId != null)
        {
            var app = await db.Applications.Where(a => a.Id == req.ApplicationId)
                .Select(a => new { a.CandidateId, a.Candidate!.FullName }).FirstOrDefaultAsync(ct)
                ?? throw ApiException.Validation("applicationId", "Application not found.");
            candidateName = app.FullName;
            candidateId = app.CandidateId;
        }
        var trainee = req.TraineeName.TrimToNull() ?? candidateName
                      ?? throw ApiException.Validation("traineeName", "Enter the trainee's name or link a candidate application.");

        var programIds = req.Items.Where(i => i.TrainingProgramId != null).Select(i => i.TrainingProgramId!.Value).Distinct().ToList();
        var programTitles = await db.TrainingPrograms.Where(p => programIds.Contains(p.Id)).ToDictionaryAsync(p => p.Id, p => p.Title, ct);
        if (programTitles.Count != programIds.Count) throw ApiException.Validation("items", "One or more training programs do not exist.");

        TrainingPlan plan;
        var isNew = id == null;
        if (isNew)
        {
            plan = new TrainingPlan { CreatedById = current.Id };
            db.TrainingPlans.Add(plan);
        }
        else
        {
            plan = await db.TrainingPlans.Include(p => p.Items).FirstOrDefaultAsync(p => p.Id == id, ct) ?? throw ApiException.NotFound("Training plan");
            plan.UpdatedAt = DateTime.UtcNow;
        }

        plan.Title = req.Title.Trim();
        plan.Description = req.Description.TrimToNull();
        plan.Objectives = req.Objectives.TrimToNull();
        plan.HiringRequestId = req.HiringRequestId;
        plan.ApplicationId = req.ApplicationId;
        plan.TraineeName = trainee;
        plan.TrainerName = req.TrainerName.TrimToNull();
        plan.StartDate = req.StartDate;
        plan.EndDate = req.EndDate;
        plan.Notes = req.Notes.TrimToNull();

        // Keep progress of items that still exist (matched by title), replace the rest.
        var old = plan.Items.ToList();
        var order = 0;
        var newItems = new List<TrainingPlanItem>();
        foreach (var input in req.Items)
        {
            var title = input.Title.TrimToNull() ?? (input.TrainingProgramId != null ? programTitles[input.TrainingProgramId.Value] : null);
            if (title == null) throw ApiException.Validation("items", "Each item needs a title or a training program.");
            var existing = old.FirstOrDefault(o => o.Title == title && o.TrainingProgramId == input.TrainingProgramId);
            if (existing != null) { old.Remove(existing); existing.SortOrder = order++; newItems.Add(existing); continue; }
            newItems.Add(new TrainingPlanItem { Title = title, TrainingProgramId = input.TrainingProgramId, SortOrder = order++ });
        }
        db.TrainingPlanItems.RemoveRange(old);
        plan.Items = newItems;
        UpdateStatus(plan);

        if (isNew && candidateId != null)
            await notifications.NotifyAsync(candidateId.Value, NotificationType.Training, "Training plan assigned",
                $"A training plan \"{plan.Title}\" was assigned to you.", "/candidate/training", true, ct);
        await db.SaveChangesAsync(ct);
        audit.Log(isNew ? "training.plan_created" : "training.plan_updated", nameof(TrainingPlan), plan.Id, plan.Title);
        await db.SaveChangesAsync(ct);
        return await GetPlanAsync(plan.Id, ct);
    }

    public async Task<TrainingPlanDto> SetStatusAsync(int id, TrainingPlanStatus status, CancellationToken ct)
    {
        var plan = await db.TrainingPlans.Include(p => p.Items).FirstOrDefaultAsync(p => p.Id == id, ct) ?? throw ApiException.NotFound("Training plan");
        if (status == TrainingPlanStatus.Completed && plan.Items.Any(i => !i.IsCompleted))
            throw ApiException.Conflict("Complete all training items before marking the plan as completed.", "items_incomplete");
        plan.Status = status;
        plan.UpdatedAt = DateTime.UtcNow;
        audit.Log("training.plan_status", nameof(TrainingPlan), id, status.ToString());
        await db.SaveChangesAsync(ct);
        return await GetPlanAsync(id, ct);
    }

    public async Task<TrainingPlanDto> SetItemProgressAsync(int planId, int itemId, TrainingItemProgressRequest req, CancellationToken ct)
    {
        var plan = await db.TrainingPlans.Include(p => p.Items).FirstOrDefaultAsync(p => p.Id == planId, ct) ?? throw ApiException.NotFound("Training plan");
        if (plan.Status == TrainingPlanStatus.Cancelled) throw ApiException.Conflict("The plan is cancelled.", "invalid_state");
        var item = plan.Items.FirstOrDefault(i => i.Id == itemId) ?? throw ApiException.NotFound("Training item");
        item.IsCompleted = req.IsCompleted;
        item.CompletedAt = req.IsCompleted ? item.CompletedAt ?? DateTime.UtcNow : null;
        item.CertificateReference = req.CertificateReference.TrimToNull();
        UpdateStatus(plan);
        plan.UpdatedAt = DateTime.UtcNow;
        audit.Log("training.item_progress", nameof(TrainingPlan), planId, $"item={itemId}; completed={req.IsCompleted}");
        await db.SaveChangesAsync(ct);
        return await GetPlanAsync(planId, ct);
    }

    private static void UpdateStatus(TrainingPlan plan)
    {
        if (plan.Status == TrainingPlanStatus.Cancelled) return;
        var done = plan.Items.Count(i => i.IsCompleted);
        plan.Status = plan.Items.Count > 0 && done == plan.Items.Count ? TrainingPlanStatus.Completed
            : done > 0 ? TrainingPlanStatus.InProgress
            : plan.Status == TrainingPlanStatus.Completed ? TrainingPlanStatus.InProgress : plan.Status;
    }
}

public class NotificationQueryService(AppDbContext db, ICurrentUser current)
{
    public async Task<PagedResult<NotificationDto>> MineAsync(PageQuery q, bool unreadOnly, CancellationToken ct)
    {
        var me = current.Id;
        var query = db.Notifications.AsNoTracking().Where(n => n.RecipientId == me);
        if (unreadOnly) query = query.Where(n => !n.IsRead);
        return await query.OrderByDescending(n => n.CreatedAt)
            .Select(n => new NotificationDto(n.Id, n.Type.ToString(), n.Title, n.Message, n.Link, n.IsRead, n.CreatedAt))
            .ToPagedAsync(q, ct);
    }

    public async Task<UnreadCountDto> UnreadCountAsync(CancellationToken ct)
    {
        var me = current.Id;
        return new UnreadCountDto(await db.Notifications.CountAsync(n => n.RecipientId == me && !n.IsRead, ct));
    }

    public async Task MarkReadAsync(int id, CancellationToken ct)
    {
        var me = current.Id;
        // Filtering by recipient makes another user's notification indistinguishable from a missing one (no IDOR).
        var n = await db.Notifications.FirstOrDefaultAsync(x => x.Id == id && x.RecipientId == me, ct) ?? throw ApiException.NotFound("Notification");
        if (n.IsRead) return;
        n.IsRead = true;
        n.ReadAt = DateTime.UtcNow;
        await db.SaveChangesAsync(ct);
    }

    public async Task MarkAllReadAsync(CancellationToken ct)
    {
        var me = current.Id;
        var now = DateTime.UtcNow;
        await db.Notifications.Where(n => n.RecipientId == me && !n.IsRead)
            .ExecuteUpdateAsync(s => s.SetProperty(n => n.IsRead, true).SetProperty(n => n.ReadAt, now), ct);
    }
}
