using HRHiringSystemAPI.Data;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HRHiringSystemAPI.Services;

/// <summary>
/// Workforce requisition workflow: Draft → InReview (OD → Training → Final, configurable) → Approved.
/// Reviewers need the stage's permission, re-checked from the database on every decision.
/// The creator of a request can never approve it (segregation of duties).
/// </summary>
public class HiringRequestService(
    AppDbContext db, ICurrentUser current, IAuditService audit, INotificationService notifications)
{
    private async Task<HashSet<string>> MyPermissionsAsync(CancellationToken ct) =>
        (await db.UserClaims.AsNoTracking()
            .Where(c => c.UserId == current.Id && c.ClaimType == Permissions.ClaimType)
            .Select(c => c.ClaimValue!).ToListAsync(ct)).ToHashSet();

    public async Task<PagedResult<HiringRequestListItemDto>> ListAsync(HiringRequestQuery q, CancellationToken ct)
    {
        var me = current.Id;
        var perms = (await MyPermissionsAsync(ct)).ToList();
        var query = db.HiringRequests.AsNoTracking();
        if (q.Status != null) query = query.Where(h => h.Status == q.Status);
        if (q.DepartmentId != null) query = query.Where(h => h.DepartmentId == q.DepartmentId);
        if (q.Priority != null) query = query.Where(h => h.Priority == q.Priority);
        if (q.Mine) query = query.Where(h => h.CreatedById == me);
        if (q.AwaitingMyReview)
            query = query.Where(h => h.Status == HiringRequestStatus.InReview && h.CreatedById != me &&
                                     perms.Contains(h.CurrentStage!.RequiredPermission));
        if (q.Search.TrimToNull() is { } s)
            query = query.Where(h => h.Title.Contains(s) || h.Department!.Name.Contains(s) || h.Reason.Contains(s));

        query = (q.SortBy?.ToLowerInvariant()) switch
        {
            "priority" => q.Desc ? query.OrderByDescending(h => h.Priority == Priority.Critical ? 3 : h.Priority == Priority.High ? 2 : h.Priority == Priority.Medium ? 1 : 0)
                                 : query.OrderBy(h => h.Priority == Priority.Critical ? 3 : h.Priority == Priority.High ? 2 : h.Priority == Priority.Medium ? 1 : 0),
            "expected" => q.Desc ? query.OrderByDescending(h => h.ExpectedHireDate) : query.OrderBy(h => h.ExpectedHireDate),
            "title" => q.Desc ? query.OrderByDescending(h => h.Title) : query.OrderBy(h => h.Title),
            _ => q.Desc ? query.OrderByDescending(h => h.CreatedAt) : query.OrderBy(h => h.CreatedAt)
        };

        return await query.Select(h => new HiringRequestListItemDto(
            h.Id, h.Title, h.Department!.Name, h.Headcount, h.Priority, h.Status,
            h.CurrentStage != null ? h.CurrentStage.Code : null, h.CurrentStage != null ? h.CurrentStage.Name : null,
            h.CreatedBy!.FullName, h.CreatedAt, h.ExpectedHireDate,
            h.Status == HiringRequestStatus.InReview && h.CreatedById != me && perms.Contains(h.CurrentStage!.RequiredPermission)))
            .ToPagedAsync(q, ct);
    }

    public async Task<HiringRequestDto> GetAsync(int id, CancellationToken ct)
    {
        var h = await db.HiringRequests.AsNoTracking()
            .Include(x => x.Department).Include(x => x.CreatedBy).Include(x => x.CurrentStage)
            .Include(x => x.Skills).Include(x => x.TrainingRequirements)
            .Include(x => x.Approvals).ThenInclude(a => a.Stage)
            .Include(x => x.Approvals).ThenInclude(a => a.Reviewer)
            .AsSplitQuery()
            .FirstOrDefaultAsync(x => x.Id == id, ct) ?? throw ApiException.NotFound("Hiring request");

        var perms = await MyPermissionsAsync(ct);
        var jobs = await JobService.ToSummaries(db.Jobs.AsNoTracking().Where(j => j.HiringRequestId == id), db, null, DateTime.UtcNow)
            .ToListAsync(ct);
        var allocated = jobs.Where(j => j.Status != JobStatus.Archived).Sum(j => j.Openings);
        var stages = await db.ApprovalStages.AsNoTracking().OrderBy(s => s.SortOrder)
            .Select(s => new ApprovalStageDto(s.Id, s.Code, s.Name, s.SortOrder, s.RequiredPermission, s.IsActive)).ToListAsync(ct);

        var editable = h.Status is HiringRequestStatus.Draft or HiringRequestStatus.ChangesRequested;
        var canReview = h.Status == HiringRequestStatus.InReview && h.CreatedById != current.Id &&
                        h.CurrentStage != null && perms.Contains(h.CurrentStage.RequiredPermission);
        var canCancel = h.Status is HiringRequestStatus.Draft or HiringRequestStatus.InReview or HiringRequestStatus.ChangesRequested
                        || (h.Status == HiringRequestStatus.Approved && jobs.All(j => j.Status is JobStatus.Draft or JobStatus.Archived));

        return new HiringRequestDto(
            h.Id, h.Title, h.DepartmentId, h.Department!.Name, h.Headcount, h.EmploymentType, h.WorkMode, h.Location,
            h.Description, h.Responsibilities, h.Qualifications, h.MinExperienceYears, h.EducationLevel,
            h.SalaryMin, h.SalaryMax, h.Currency, h.Priority, h.Reason, h.ExpectedHireDate, h.Status,
            h.CurrentStage?.Code, h.CurrentStage?.Name, h.CreatedById, h.CreatedBy!.FullName,
            h.CreatedAt, h.UpdatedAt, h.SubmittedAt, h.DecidedAt,
            h.Skills.OrderByDescending(s => s.IsRequired).ThenBy(s => s.Name).Select(s => new SkillDto(s.Name, s.IsRequired)).ToList(),
            h.Approvals.OrderBy(a => a.CreatedAt).Select(a => new ApprovalDto(a.Id, a.Stage!.Code, a.Stage.Name,
                a.Reviewer!.FullName, a.Decision, a.Comments, a.CreatedAt)).ToList(),
            h.TrainingRequirements.OrderBy(t => t.Id).Select(t => new TrainingRequirementDto(t.Id, t.Title, t.Type,
                t.Description, t.DurationHours, t.IsMandatory)).ToList(),
            jobs, stages, Math.Max(0, h.Headcount - allocated),
            editable, editable, canReview, canCancel,
            h.Status == HiringRequestStatus.Approved && h.Headcount - allocated > 0);
    }

    public async Task<HiringRequestDto> CreateAsync(HiringRequestUpsert req, CancellationToken ct)
    {
        await ValidateAsync(req, ct);
        var h = new HiringRequest { CreatedById = current.Id };
        Apply(h, req);
        db.HiringRequests.Add(h);
        await db.SaveChangesAsync(ct);
        audit.Log("hiring_request.created", nameof(HiringRequest), h.Id, h.Title);
        await db.SaveChangesAsync(ct);
        return await GetAsync(h.Id, ct);
    }

    public async Task<HiringRequestDto> UpdateAsync(int id, HiringRequestUpsert req, CancellationToken ct)
    {
        var h = await db.HiringRequests.Include(x => x.Skills).FirstOrDefaultAsync(x => x.Id == id, ct)
                ?? throw ApiException.NotFound("Hiring request");
        if (h.Status is not (HiringRequestStatus.Draft or HiringRequestStatus.ChangesRequested))
            throw ApiException.Conflict("Only draft requests or requests returned for changes can be edited.", "invalid_state");
        await ValidateAsync(req, ct);
        db.HiringRequestSkills.RemoveRange(h.Skills);
        h.Skills.Clear();
        Apply(h, req);
        h.UpdatedAt = DateTime.UtcNow;
        audit.Log("hiring_request.updated", nameof(HiringRequest), h.Id);
        await db.SaveChangesAsync(ct);
        return await GetAsync(id, ct);
    }

    public async Task<HiringRequestDto> SubmitAsync(int id, CancellationToken ct)
    {
        var h = await db.HiringRequests.FirstOrDefaultAsync(x => x.Id == id, ct) ?? throw ApiException.NotFound("Hiring request");
        if (h.Status is not (HiringRequestStatus.Draft or HiringRequestStatus.ChangesRequested))
            throw ApiException.Conflict("This request has already been submitted.", "invalid_state");
        var first = await db.ApprovalStages.Where(s => s.IsActive).OrderBy(s => s.SortOrder).FirstOrDefaultAsync(ct)
                    ?? throw ApiException.Conflict("No approval stages are active. Ask an administrator to configure them.", "no_active_stage");

        h.Status = HiringRequestStatus.InReview;
        h.CurrentStageId = first.Id;
        h.SubmittedAt = DateTime.UtcNow;
        h.DecidedAt = null;
        audit.Log("hiring_request.submitted", nameof(HiringRequest), h.Id, $"stage={first.Code}");
        await NotifyReviewersAsync(h, first, ct);
        await db.SaveChangesAsync(ct);
        return await GetAsync(id, ct);
    }

    public async Task<HiringRequestDto> ReviewAsync(int id, ReviewRequest req, CancellationToken ct)
    {
        var h = await db.HiringRequests.Include(x => x.CurrentStage).Include(x => x.TrainingRequirements)
                    .FirstOrDefaultAsync(x => x.Id == id, ct) ?? throw ApiException.NotFound("Hiring request");
        if (h.Status != HiringRequestStatus.InReview || h.CurrentStage == null)
            throw ApiException.Conflict("This request is not awaiting review.", "invalid_state");
        var stage = h.CurrentStage;

        var perms = await MyPermissionsAsync(ct);
        if (!perms.Contains(stage.RequiredPermission))
            throw ApiException.Forbidden($"You are not authorized to review the {stage.Name} stage.");
        if (h.CreatedById == current.Id)
            throw ApiException.Forbidden("You cannot review a request you created.");
        if (req.Decision != ApprovalDecision.Approved && string.IsNullOrWhiteSpace(req.Comments))
            throw ApiException.Validation("comments", "Comments are required when rejecting or requesting changes.");
        if (req.TrainingRequirements is { Count: > 0 } && stage.Code != StageCodes.Training)
            throw ApiException.Validation("trainingRequirements", "Training requirements can only be defined at the Training review stage.");

        if (req.TrainingRequirements != null && stage.Code == StageCodes.Training)
        {
            db.TrainingRequirements.RemoveRange(h.TrainingRequirements);
            foreach (var t in req.TrainingRequirements)
                h.TrainingRequirements.Add(new TrainingRequirement
                {
                    Title = t.Title.Trim(), Type = t.Type, Description = t.Description.TrimToNull(),
                    DurationHours = t.DurationHours, IsMandatory = t.IsMandatory, CreatedById = current.Id
                });
        }

        db.HiringApprovals.Add(new HiringApproval
        {
            HiringRequestId = h.Id, StageId = stage.Id, ReviewerId = current.Id,
            Decision = req.Decision, Comments = req.Comments.TrimToNull()
        });

        var link = $"/hr/hiring-requests/{h.Id}";
        switch (req.Decision)
        {
            case ApprovalDecision.Approved:
                var next = await db.ApprovalStages.Where(s => s.IsActive && s.SortOrder > stage.SortOrder)
                    .OrderBy(s => s.SortOrder).FirstOrDefaultAsync(ct);
                if (next != null)
                {
                    h.CurrentStageId = next.Id;
                    await NotifyReviewersAsync(h, next, ct);
                    await notifications.NotifyAsync(h.CreatedById, NotificationType.HiringRequest,
                        $"{stage.Name} approved", $"\"{h.Title}\" passed {stage.Name} and moved to {next.Name}.", link, false, ct);
                }
                else
                {
                    h.Status = HiringRequestStatus.Approved;
                    h.CurrentStageId = null;
                    h.DecidedAt = DateTime.UtcNow;
                    await notifications.NotifyAsync(h.CreatedById, NotificationType.HiringRequest,
                        "Hiring request approved", $"\"{h.Title}\" is fully approved. You can now create and publish the vacancy.", link, true, ct);
                }
                break;
            case ApprovalDecision.Rejected:
                h.Status = HiringRequestStatus.Rejected;
                h.CurrentStageId = null;
                h.DecidedAt = DateTime.UtcNow;
                await notifications.NotifyAsync(h.CreatedById, NotificationType.HiringRequest,
                    "Hiring request rejected", $"\"{h.Title}\" was rejected at {stage.Name}: {req.Comments}", link, true, ct);
                break;
            case ApprovalDecision.ChangesRequested:
                h.Status = HiringRequestStatus.ChangesRequested;
                h.CurrentStageId = null;
                await notifications.NotifyAsync(h.CreatedById, NotificationType.HiringRequest,
                    "Changes requested", $"{stage.Name} requested changes to \"{h.Title}\": {req.Comments}", link, true, ct);
                break;
        }
        h.UpdatedAt = DateTime.UtcNow;
        audit.Log($"hiring_request.review_{req.Decision.ToString().ToLowerInvariant()}", nameof(HiringRequest), h.Id, $"stage={stage.Code}");
        await db.SaveChangesAsync(ct);
        return await GetAsync(id, ct);
    }

    public async Task<HiringRequestDto> CancelAsync(int id, CancellationToken ct)
    {
        var dto = await GetAsync(id, ct);
        if (!dto.CanCancel) throw ApiException.Conflict("This request can no longer be cancelled.", "invalid_state");
        var h = await db.HiringRequests.FirstAsync(x => x.Id == id, ct);
        h.Status = HiringRequestStatus.Cancelled;
        h.CurrentStageId = null;
        h.UpdatedAt = DateTime.UtcNow;
        audit.Log("hiring_request.cancelled", nameof(HiringRequest), h.Id);
        await db.SaveChangesAsync(ct);
        return await GetAsync(id, ct);
    }

    private async Task NotifyReviewersAsync(HiringRequest h, ApprovalStageDefinition stage, CancellationToken ct)
    {
        var reviewerIds = await db.UserClaims.AsNoTracking()
            .Where(c => c.ClaimType == Permissions.ClaimType && c.ClaimValue == stage.RequiredPermission && c.UserId != h.CreatedById)
            .Select(c => c.UserId).Distinct().ToListAsync(ct);
        await notifications.NotifyManyAsync(reviewerIds, NotificationType.HiringRequest, $"Review needed: {stage.Name}",
            $"The hiring request \"{h.Title}\" is waiting for your {stage.Name}.", $"/hr/hiring-requests/{h.Id}", true, ct);
    }

    private async Task ValidateAsync(HiringRequestUpsert req, CancellationToken ct)
    {
        if (!await db.Departments.AnyAsync(d => d.Id == req.DepartmentId && d.IsActive, ct))
            throw ApiException.Validation("departmentId", "Department does not exist or is inactive.");
        if (req.SalaryMin != null && req.SalaryMax != null && req.SalaryMin > req.SalaryMax)
            throw ApiException.Validation("salaryMax", "Maximum salary must be greater than or equal to the minimum.");
        if ((req.SalaryMin != null || req.SalaryMax != null) && string.IsNullOrWhiteSpace(req.Currency))
            throw ApiException.Validation("currency", "Currency is required when a salary range is given.");
        if (req.ExpectedHireDate != null && req.ExpectedHireDate.Value.Date < DateTime.UtcNow.Date)
            throw ApiException.Validation("expectedHireDate", "Expected hiring date cannot be in the past.");
    }

    private static void Apply(HiringRequest h, HiringRequestUpsert req)
    {
        h.Title = req.Title.Trim();
        h.DepartmentId = req.DepartmentId;
        h.Headcount = req.Headcount;
        h.EmploymentType = req.EmploymentType;
        h.WorkMode = req.WorkMode;
        h.Location = req.Location.Trim();
        h.Description = req.Description.Trim();
        h.Responsibilities = req.Responsibilities.TrimToNull();
        h.Qualifications = req.Qualifications.TrimToNull();
        h.MinExperienceYears = req.MinExperienceYears;
        h.EducationLevel = req.EducationLevel;
        h.SalaryMin = req.SalaryMin;
        h.SalaryMax = req.SalaryMax;
        h.Currency = req.Currency.TrimToNull()?.ToUpperInvariant();
        h.Priority = req.Priority;
        h.Reason = req.Reason.Trim();
        h.ExpectedHireDate = req.ExpectedHireDate;
        foreach (var s in req.Skills.DistinctBy(s => s.Name.Trim().ToLowerInvariant()).Take(50))
            h.Skills.Add(new HiringRequestSkill { Name = s.Name.Trim(), IsRequired = s.IsRequired });
    }
}
