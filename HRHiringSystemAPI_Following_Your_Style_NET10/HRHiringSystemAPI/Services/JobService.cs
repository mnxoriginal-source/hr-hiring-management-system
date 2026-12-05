using HRHiringSystemAPI.Data;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HRHiringSystemAPI.Services;

/// <summary>
/// Vacancies. A vacancy is always created from an APPROVED hiring request and can only be
/// published while that request is approved. Lifecycle: Draft → Published ⇄ Unpublished → Closed → Archived.
/// </summary>
public class JobService(AppDbContext db, ICurrentUser current, IAuditService audit)
{
    public static IQueryable<JobSummaryDto> ToSummaries(IQueryable<Job> q, AppDbContext db, int? candidateId, DateTime now) =>
        q.Select(j => new JobSummaryDto(
            j.Id, j.Title, j.Department!.Name, j.Location, j.EmploymentType, j.WorkMode, j.Status,
            j.ApplicationDeadline, j.PublishedAt, j.Openings, j.Applications.Count(),
            j.Status == JobStatus.Published && (j.ApplicationDeadline == null || j.ApplicationDeadline > now),
            candidateId != null && db.SavedJobs.Any(s => s.JobId == j.Id && s.CandidateId == candidateId),
            j.SalaryMin, j.SalaryMax, j.Currency,
            j.Skills.OrderByDescending(s => s.IsRequired).ThenBy(s => s.Name).Select(s => s.Name).ToList()));

    private static IQueryable<Job> ApplyFilters(IQueryable<Job> query, JobQuery q)
    {
        if (q.DepartmentId != null) query = query.Where(j => j.DepartmentId == q.DepartmentId);
        if (q.EmploymentType != null) query = query.Where(j => j.EmploymentType == q.EmploymentType);
        if (q.WorkMode != null) query = query.Where(j => j.WorkMode == q.WorkMode);
        if (q.Location.TrimToNull() is { } loc) query = query.Where(j => j.Location.Contains(loc));
        if (q.Search.TrimToNull() is { } s)
            query = query.Where(j => j.Title.Contains(s) || j.Description.Contains(s) || j.Skills.Any(k => k.Name.Contains(s)));
        return query;
    }

    private static IQueryable<Job> ApplySort(IQueryable<Job> query, JobQuery q) => (q.SortBy?.ToLowerInvariant()) switch
    {
        "deadline" => q.Desc ? query.OrderByDescending(j => j.ApplicationDeadline) : query.OrderBy(j => j.ApplicationDeadline),
        "title" => q.Desc ? query.OrderByDescending(j => j.Title) : query.OrderBy(j => j.Title),
        "applications" => q.Desc ? query.OrderByDescending(j => j.Applications.Count) : query.OrderBy(j => j.Applications.Count),
        "created" => q.Desc ? query.OrderByDescending(j => j.CreatedAt) : query.OrderBy(j => j.CreatedAt),
        _ => q.Desc ? query.OrderByDescending(j => j.PublishedAt ?? j.CreatedAt) : query.OrderBy(j => j.PublishedAt ?? j.CreatedAt)
    };

    /// <summary>Public job board: only published vacancies that are still accepting applications.</summary>
    public async Task<PagedResult<JobSummaryDto>> PublicListAsync(JobQuery q, CancellationToken ct)
    {
        var now = DateTime.UtcNow;
        var query = db.Jobs.AsNoTracking().Where(j => j.Status == JobStatus.Published &&
                                                      (j.ApplicationDeadline == null || j.ApplicationDeadline > now));
        query = ApplySort(ApplyFilters(query, q), q);
        var candidateId = current.IsCandidate ? current.IdOrNull : null;
        return await ToSummaries(query, db, candidateId, now).ToPagedAsync(q, ct);
    }

    public async Task<PagedResult<JobSummaryDto>> ManageListAsync(JobQuery q, CancellationToken ct)
    {
        var query = db.Jobs.AsNoTracking();
        query = q.Status != null ? query.Where(j => j.Status == q.Status) : query.Where(j => j.Status != JobStatus.Archived);
        if (q.HiringRequestId != null) query = query.Where(j => j.HiringRequestId == q.HiringRequestId);
        query = ApplySort(ApplyFilters(query, q), q);
        return await ToSummaries(query, db, null, DateTime.UtcNow).ToPagedAsync(q, ct);
    }

    public async Task<PagedResult<JobSummaryDto>> SavedJobsAsync(PageQuery q, CancellationToken ct)
    {
        var me = current.Id;
        var query = db.Jobs.AsNoTracking()
            .Where(j => db.SavedJobs.Any(s => s.JobId == j.Id && s.CandidateId == me) && j.Status != JobStatus.Archived)
            .OrderByDescending(j => db.SavedJobs.Where(s => s.JobId == j.Id && s.CandidateId == me).Select(s => s.SavedAt).FirstOrDefault());
        return await ToSummaries(query, db, me, DateTime.UtcNow).ToPagedAsync(q, ct);
    }

    public async Task<JobDto> GetAsync(int id, CancellationToken ct)
    {
        var staff = current.IsHr || current.IsAdmin;
        var j = await db.Jobs.AsNoTracking()
            .Include(x => x.Department).Include(x => x.Skills).Include(x => x.HiringRequest).Include(x => x.CreatedBy)
            .AsSplitQuery()
            .FirstOrDefaultAsync(x => x.Id == id, ct) ?? throw ApiException.NotFound("Job");
        if (!staff && j.Status != JobStatus.Published) throw ApiException.NotFound("Job");

        var now = DateTime.UtcNow;
        bool saved = false; int? myApp = null;
        if (current.IsCandidate)
        {
            var me = current.Id;
            saved = await db.SavedJobs.AnyAsync(s => s.JobId == id && s.CandidateId == me, ct);
            myApp = await db.Applications.Where(a => a.JobId == id && a.CandidateId == me).Select(a => (int?)a.Id).FirstOrDefaultAsync(ct);
        }
        int? appCount = null, hired = null;
        if (staff)
        {
            appCount = await db.Applications.CountAsync(a => a.JobId == id, ct);
            hired = await db.Applications.CountAsync(a => a.JobId == id && a.Stage == ApplicationStage.Hired, ct);
        }

        return new JobDto(j.Id, j.Title, j.DepartmentId, j.Department!.Name, j.Description, j.Responsibilities,
            j.Qualifications, j.MinExperienceYears, j.EducationLevel, j.EmploymentType, j.WorkMode, j.Location,
            j.SalaryMin, j.SalaryMax, j.Currency, j.Openings, j.ApplicationDeadline, j.Status, j.PublishedAt, j.ClosedAt, j.CreatedAt,
            j.Skills.OrderByDescending(s => s.IsRequired).ThenBy(s => s.Name).Select(s => new SkillDto(s.Name, s.IsRequired)).ToList(),
            SplitCsv(j.RequiredCertifications),
            j.Status == JobStatus.Published && (j.ApplicationDeadline == null || j.ApplicationDeadline > now),
            saved, myApp,
            staff ? j.HiringRequestId : null, staff ? j.HiringRequest?.Title : null, staff ? j.CreatedBy?.FullName : null,
            staff ? PipelineRules.Parse(j.PipelineStages) : null, appCount, hired);
    }

    public async Task<JobDto> CreateAsync(JobUpsert req, CancellationToken ct)
    {
        var hr = await db.HiringRequests.FirstOrDefaultAsync(h => h.Id == req.HiringRequestId, ct)
                 ?? throw ApiException.Validation("hiringRequestId", "A valid hiring request is required.");
        if (hr.Status != HiringRequestStatus.Approved)
            throw ApiException.Conflict("Vacancies can only be created from a fully approved hiring request.", "request_not_approved");
        await ValidateAsync(req, hr, null, ct);

        var job = new Job
        {
            HiringRequestId = hr.Id, CreatedById = current.Id, Status = JobStatus.Draft,
            PipelineStages = PipelineRules.DefaultPipeline
        };
        Apply(job, req);
        db.Jobs.Add(job);
        await db.SaveChangesAsync(ct);
        audit.Log("job.created", nameof(Job), job.Id, job.Title);
        await db.SaveChangesAsync(ct);
        return await GetAsync(job.Id, ct);
    }

    public async Task<JobDto> UpdateAsync(int id, JobUpsert req, CancellationToken ct)
    {
        var job = await db.Jobs.Include(j => j.Skills).Include(j => j.HiringRequest).FirstOrDefaultAsync(j => j.Id == id, ct)
                  ?? throw ApiException.NotFound("Job");
        if (job.Status is JobStatus.Closed or JobStatus.Archived)
            throw ApiException.Conflict("Closed or archived vacancies cannot be edited.", "invalid_state");
        await ValidateAsync(req, job.HiringRequest!, job, ct);
        if (job.Status == JobStatus.Published && req.ApplicationDeadline != null && req.ApplicationDeadline <= DateTime.UtcNow)
            throw ApiException.Validation("applicationDeadline", "A published vacancy needs a future deadline.");
        db.JobSkills.RemoveRange(job.Skills);
        job.Skills.Clear();
        Apply(job, req);
        job.UpdatedAt = DateTime.UtcNow;
        audit.Log("job.updated", nameof(Job), id);
        await db.SaveChangesAsync(ct);
        return await GetAsync(id, ct);
    }

    public async Task<JobDto> PublishAsync(int id, CancellationToken ct)
    {
        var job = await db.Jobs.Include(j => j.HiringRequest).FirstOrDefaultAsync(j => j.Id == id, ct) ?? throw ApiException.NotFound("Job");
        if (job.Status is not (JobStatus.Draft or JobStatus.Unpublished or JobStatus.Closed))
            throw ApiException.Conflict($"A {job.Status} vacancy cannot be published.", "invalid_state");
        if (job.HiringRequest?.Status != HiringRequestStatus.Approved)
            throw ApiException.Conflict("The hiring request for this vacancy is not approved, so it cannot be published.", "request_not_approved");
        if (job.ApplicationDeadline != null && job.ApplicationDeadline <= DateTime.UtcNow)
            throw ApiException.Conflict("The application deadline has passed. Update the deadline before publishing.", "deadline_passed");
        job.Status = JobStatus.Published;
        job.PublishedAt ??= DateTime.UtcNow;
        job.ClosedAt = null;
        job.UpdatedAt = DateTime.UtcNow;
        audit.Log("job.published", nameof(Job), id);
        await db.SaveChangesAsync(ct);
        return await GetAsync(id, ct);
    }

    public Task<JobDto> UnpublishAsync(int id, CancellationToken ct) =>
        TransitionAsync(id, [JobStatus.Published], JobStatus.Unpublished, "job.unpublished", ct);

    public Task<JobDto> CloseAsync(int id, CancellationToken ct) =>
        TransitionAsync(id, [JobStatus.Published, JobStatus.Unpublished], JobStatus.Closed, "job.closed", ct);

    public Task<JobDto> ArchiveAsync(int id, CancellationToken ct) =>
        TransitionAsync(id, [JobStatus.Draft, JobStatus.Unpublished, JobStatus.Closed], JobStatus.Archived, "job.archived", ct);

    private async Task<JobDto> TransitionAsync(int id, JobStatus[] from, JobStatus to, string action, CancellationToken ct)
    {
        var job = await db.Jobs.FirstOrDefaultAsync(j => j.Id == id, ct) ?? throw ApiException.NotFound("Job");
        if (!from.Contains(job.Status))
            throw ApiException.Conflict($"A {job.Status} vacancy cannot be moved to {to}.", "invalid_state");
        job.Status = to;
        if (to == JobStatus.Closed) job.ClosedAt = DateTime.UtcNow;
        job.UpdatedAt = DateTime.UtcNow;
        audit.Log(action, nameof(Job), id);
        await db.SaveChangesAsync(ct);
        return await GetAsync(id, ct);
    }

    public async Task<JobDto> UpdatePipelineAsync(int id, PipelineConfigRequest req, CancellationToken ct)
    {
        var job = await db.Jobs.FirstOrDefaultAsync(j => j.Id == id, ct) ?? throw ApiException.NotFound("Job");
        var stages = PipelineRules.Parse(PipelineRules.Serialize(req.Stages));
        var inUse = await db.Applications.Where(a => a.JobId == id).Select(a => a.Stage).Distinct().ToListAsync(ct);
        var removedInUse = inUse.Where(s => !stages.Contains(s)).ToList();
        if (removedInUse.Count > 0)
            throw ApiException.Conflict($"These stages still contain applications: {string.Join(", ", removedInUse)}.", "stage_in_use");
        job.PipelineStages = PipelineRules.Serialize(stages);
        job.UpdatedAt = DateTime.UtcNow;
        audit.Log("job.pipeline_updated", nameof(Job), id, job.PipelineStages);
        await db.SaveChangesAsync(ct);
        return await GetAsync(id, ct);
    }

    public async Task<JobPipelineDto> PipelineAsync(int id, CancellationToken ct)
    {
        var job = await db.Jobs.AsNoTracking().Where(j => j.Id == id).Select(j => new { j.Id, j.Title, j.PipelineStages })
                      .FirstOrDefaultAsync(ct) ?? throw ApiException.NotFound("Job");
        var cards = await db.Applications.AsNoTracking().Where(a => a.JobId == id)
            .OrderByDescending(a => a.StageChangedAt)
            .Select(a => new
            {
                a.Stage,
                Card = new PipelineCardDto(a.Id, a.CandidateId, a.Candidate!.FullName, a.AppliedAt, a.StageChangedAt,
                    a.Screenings.OrderByDescending(s => s.CreatedAt).Select(s => (decimal?)s.OverallScore).FirstOrDefault(),
                    a.Interviews.Count(i => i.Status != InterviewStatus.Cancelled))
            }).ToListAsync(ct);
        var stages = PipelineRules.Parse(job.PipelineStages);
        return new JobPipelineDto(job.Id, job.Title, stages.Select(s =>
        {
            var list = cards.Where(c => c.Stage == s).Select(c => c.Card).ToList();
            return new PipelineColumnDto(s, list.Count, list);
        }).ToList());
    }

    public async Task SaveAsync(int id, bool save, CancellationToken ct)
    {
        var me = current.Id;
        var existing = await db.SavedJobs.FindAsync([me, id], ct);
        if (save)
        {
            if (existing != null) return;
            if (!await db.Jobs.AnyAsync(j => j.Id == id && j.Status == JobStatus.Published, ct)) throw ApiException.NotFound("Job");
            db.SavedJobs.Add(new SavedJob { CandidateId = me, JobId = id });
        }
        else if (existing != null)
        {
            db.SavedJobs.Remove(existing);
        }
        await db.SaveChangesAsync(ct);
    }

    private async Task ValidateAsync(JobUpsert req, HiringRequest hr, Job? existing, CancellationToken ct)
    {
        if (!await db.Departments.AnyAsync(d => d.Id == req.DepartmentId && d.IsActive, ct))
            throw ApiException.Validation("departmentId", "Department does not exist or is inactive.");
        if (req.SalaryMin != null && req.SalaryMax != null && req.SalaryMin > req.SalaryMax)
            throw ApiException.Validation("salaryMax", "Maximum salary must be greater than or equal to the minimum.");
        if ((req.SalaryMin != null || req.SalaryMax != null) && string.IsNullOrWhiteSpace(req.Currency))
            throw ApiException.Validation("currency", "Currency is required when a salary range is given.");
        if (existing == null && req.ApplicationDeadline != null && req.ApplicationDeadline <= DateTime.UtcNow)
            throw ApiException.Validation("applicationDeadline", "The application deadline must be in the future.");

        var allocated = await db.Jobs.Where(j => j.HiringRequestId == hr.Id && j.Status != JobStatus.Archived && j.Id != (existing == null ? 0 : existing.Id))
            .SumAsync(j => (int?)j.Openings, ct) ?? 0;
        if (allocated + req.Openings > hr.Headcount)
            throw ApiException.Validation("openings",
                $"The hiring request approved {hr.Headcount} position(s); only {Math.Max(0, hr.Headcount - allocated)} remain unallocated.");
    }

    private static void Apply(Job job, JobUpsert req)
    {
        job.Title = req.Title.Trim();
        job.DepartmentId = req.DepartmentId;
        job.Description = req.Description.Trim();
        job.Responsibilities = req.Responsibilities.TrimToNull();
        job.Qualifications = req.Qualifications.TrimToNull();
        job.MinExperienceYears = req.MinExperienceYears;
        job.EducationLevel = req.EducationLevel;
        job.EmploymentType = req.EmploymentType;
        job.WorkMode = req.WorkMode;
        job.Location = req.Location.Trim();
        job.SalaryMin = req.SalaryMin;
        job.SalaryMax = req.SalaryMax;
        job.Currency = req.Currency.TrimToNull()?.ToUpperInvariant();
        job.Openings = req.Openings;
        job.ApplicationDeadline = req.ApplicationDeadline;
        var certs = req.RequiredCertifications.CleanNames(30);
        job.RequiredCertifications = certs.Count == 0 ? null : string.Join(",", certs.Select(c => c.Replace(",", " ")));
        foreach (var s in req.Skills.DistinctBy(s => s.Name.Trim().ToLowerInvariant()).Take(50))
            job.Skills.Add(new JobSkill { Name = s.Name.Trim(), IsRequired = s.IsRequired });
    }

    public static List<string> SplitCsv(string? csv) =>
        (csv ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries).ToList();
}
