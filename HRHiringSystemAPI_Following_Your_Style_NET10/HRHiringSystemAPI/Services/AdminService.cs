using System.Security.Claims;
using HRHiringSystemAPI.Data;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using HRHiringSystemAPI.Repo;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace HRHiringSystemAPI.Services;

public class AdminService(
    AppDbContext db,
    UserManager<AppUser> users,
    TokenService tokens,
    IAuditService audit,
    INotificationService notifications,
    ICurrentUser current)
{
    private IQueryable<AppUser> HrUsers =>
        db.Users.Where(u => db.UserRoles.Any(ur => ur.UserId == u.Id &&
                                                   db.Roles.Any(r => r.Id == ur.RoleId && r.Name == Roles.HR)));

    public async Task<PagedResult<HrUserDto>> ListHrAsync(HrUserQuery q, CancellationToken ct)
    {
        var query = HrUsers.AsNoTracking();
        if (q.IsActive != null) query = query.Where(u => u.IsActive == q.IsActive);
        if (q.DepartmentId != null) query = query.Where(u => u.DepartmentId == q.DepartmentId);
        if (q.Search.TrimToNull() is { } s)
            query = query.Where(u => u.FullName.Contains(s) || u.Email!.Contains(s) || (u.Position != null && u.Position.Contains(s)));
        query = (q.SortBy?.ToLowerInvariant()) switch
        {
            "name" => q.Desc ? query.OrderByDescending(u => u.FullName) : query.OrderBy(u => u.FullName),
            "lastlogin" => q.Desc ? query.OrderByDescending(u => u.LastLoginAt) : query.OrderBy(u => u.LastLoginAt),
            _ => q.Desc ? query.OrderByDescending(u => u.CreatedAt) : query.OrderBy(u => u.CreatedAt)
        };
        var page = await query.Select(u => new
        {
            u.Id, u.FullName, u.Email, u.PhoneNumber, u.Position, u.DepartmentId,
            DepartmentName = u.Department != null ? u.Department.Name : null,
            u.IsActive, u.MustChangePassword, u.CreatedAt, u.LastLoginAt
        }).ToPagedAsync(q, ct);

        var ids = page.Items.Select(i => i.Id).ToList();
        var perms = await PermissionsFor(ids, ct);
        return new PagedResult<HrUserDto>(page.Items.Select(u => new HrUserDto(u.Id, u.FullName, u.Email ?? "",
            u.PhoneNumber, u.Position, u.DepartmentId, u.DepartmentName, u.IsActive, u.MustChangePassword,
            perms.GetValueOrDefault(u.Id) ?? [], u.CreatedAt, u.LastLoginAt)).ToList(), page.Page, page.PageSize, page.TotalCount);
    }

    public async Task<HrUserDto> GetHrAsync(int id, CancellationToken ct)
    {
        var u = await HrUsers.AsNoTracking().Include(x => x.Department).FirstOrDefaultAsync(x => x.Id == id, ct)
                ?? throw ApiException.NotFound("HR account");
        var perms = await PermissionsFor([id], ct);
        return new HrUserDto(u.Id, u.FullName, u.Email ?? "", u.PhoneNumber, u.Position, u.DepartmentId,
            u.Department?.Name, u.IsActive, u.MustChangePassword, perms.GetValueOrDefault(id) ?? [], u.CreatedAt, u.LastLoginAt);
    }

    public async Task<HrUserDto> CreateHrAsync(CreateHrUserRequest req, CancellationToken ct)
    {
        var permissions = ValidatePermissions(req.Permissions);
        await EnsureDepartmentAsync(req.DepartmentId, ct);
        if (await users.FindByEmailAsync(req.Email.Trim()) != null)
            throw ApiException.Conflict("An account with this email already exists.", "email_taken");

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var user = new AppUser
        {
            UserName = req.Email.Trim(), Email = req.Email.Trim(), EmailConfirmed = true,
            FullName = req.FullName.Trim(), PhoneNumber = req.Phone.TrimToNull(), Position = req.Position.TrimToNull(),
            DepartmentId = req.DepartmentId, MustChangePassword = true, CreatedById = current.Id
        };
        IdentityErrors.ThrowIfFailed(await users.CreateAsync(user, req.Password));
        IdentityErrors.ThrowIfFailed(await users.AddToRoleAsync(user, Roles.HR));
        if (permissions.Count > 0)
            IdentityErrors.ThrowIfFailed(await users.AddClaimsAsync(user, permissions.Select(p => new Claim(Permissions.ClaimType, p))));

        // The password itself is never emailed; the administrator hands it over securely.
        await notifications.NotifyAsync(user.Id, NotificationType.Account, "Your HR account is ready",
            "An administrator created your HR account. Sign in with the initial password provided by your administrator; you will be asked to change it.",
            "/hr", true, ct);
        audit.Log("admin.hr_created", nameof(AppUser), user.Id, $"email={user.Email}; permissions={string.Join(",", permissions)}");
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        return await GetHrAsync(user.Id, ct);
    }

    public async Task<HrUserDto> UpdateHrAsync(int id, UpdateHrUserRequest req, CancellationToken ct)
    {
        var user = await FindHrAsync(id, ct);
        var permissions = ValidatePermissions(req.Permissions);
        await EnsureDepartmentAsync(req.DepartmentId, ct);

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var newEmail = req.Email.Trim();
        if (!string.Equals(user.Email, newEmail, StringComparison.OrdinalIgnoreCase))
        {
            if (await users.FindByEmailAsync(newEmail) != null)
                throw ApiException.Conflict("An account with this email already exists.", "email_taken");
            IdentityErrors.ThrowIfFailed(await users.SetEmailAsync(user, newEmail));
            IdentityErrors.ThrowIfFailed(await users.SetUserNameAsync(user, newEmail));
        }
        user.FullName = req.FullName.Trim();
        user.PhoneNumber = req.Phone.TrimToNull();
        user.Position = req.Position.TrimToNull();
        user.DepartmentId = req.DepartmentId;
        IdentityErrors.ThrowIfFailed(await users.UpdateAsync(user));

        var existing = (await users.GetClaimsAsync(user)).Where(c => c.Type == Permissions.ClaimType).ToList();
        var toRemove = existing.Where(c => !permissions.Contains(c.Value)).ToList();
        var toAdd = permissions.Where(p => existing.All(c => c.Value != p)).Select(p => new Claim(Permissions.ClaimType, p)).ToList();
        if (toRemove.Count > 0) IdentityErrors.ThrowIfFailed(await users.RemoveClaimsAsync(user, toRemove));
        if (toAdd.Count > 0) IdentityErrors.ThrowIfFailed(await users.AddClaimsAsync(user, toAdd));

        audit.Log("admin.hr_updated", nameof(AppUser), id, $"permissions={string.Join(",", permissions)}");
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        return await GetHrAsync(id, ct);
    }

    public async Task<HrUserDto> SetActiveAsync(int id, bool active, CancellationToken ct)
    {
        var user = await FindHrAsync(id, ct);
        if (user.IsActive == active) return await GetHrAsync(id, ct);
        user.IsActive = active;
        IdentityErrors.ThrowIfFailed(await users.UpdateAsync(user));
        if (!active)
        {
            // Immediately invalidate outstanding access tokens (security-stamp check) and refresh tokens.
            await users.UpdateSecurityStampAsync(user);
            await tokens.RevokeAllAsync(id, ct);
        }
        audit.Log(active ? "admin.hr_reactivated" : "admin.hr_deactivated", nameof(AppUser), id);
        await db.SaveChangesAsync(ct);
        return await GetHrAsync(id, ct);
    }

    public async Task ResetHrPasswordAsync(int id, string newPassword, CancellationToken ct)
    {
        var user = await FindHrAsync(id, ct);
        var token = await users.GeneratePasswordResetTokenAsync(user);
        IdentityErrors.ThrowIfFailed(await users.ResetPasswordAsync(user, token, newPassword));
        user.MustChangePassword = true;
        await users.UpdateAsync(user);
        await users.ResetAccessFailedCountAsync(user);
        await users.SetLockoutEndDateAsync(user, null);
        await tokens.RevokeAllAsync(id, ct);
        audit.Log("admin.hr_password_reset", nameof(AppUser), id);
        await db.SaveChangesAsync(ct);
    }

    /// <summary>Hard delete is only allowed for HR accounts with no recruitment history; otherwise deactivate.</summary>
    public async Task DeleteHrAsync(int id, CancellationToken ct)
    {
        var user = await FindHrAsync(id, ct);
        var hasHistory =
            await db.HiringRequests.AnyAsync(x => x.CreatedById == id, ct) ||
            await db.HiringApprovals.AnyAsync(x => x.ReviewerId == id, ct) ||
            await db.Jobs.AnyAsync(x => x.CreatedById == id, ct) ||
            await db.InterviewInterviewers.AnyAsync(x => x.InterviewerId == id, ct) ||
            await db.InterviewEvaluations.AnyAsync(x => x.InterviewerId == id, ct) ||
            await db.ApplicationStageHistory.AnyAsync(x => x.ChangedById == id, ct) ||
            await db.TrainingPlans.AnyAsync(x => x.CreatedById == id, ct) ||
            await db.TrainingRequirements.AnyAsync(x => x.CreatedById == id, ct) ||
            await db.Offers.AnyAsync(x => x.CreatedById == id, ct) ||
            await db.Interviews.AnyAsync(x => x.CreatedById == id, ct);
        if (hasHistory)
            throw ApiException.Conflict("This HR account has recruitment history and cannot be deleted. Deactivate it instead.", "has_history");

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        await db.Notifications.Where(n => n.RecipientId == id).ExecuteDeleteAsync(ct);
        await db.SavedJobs.Where(n => n.CandidateId == id).ExecuteDeleteAsync(ct);
        IdentityErrors.ThrowIfFailed(await users.DeleteAsync(user));
        audit.Log("admin.hr_deleted", nameof(AppUser), id, $"email={user.Email}");
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
    }

    /// <summary>Active HR directory (used to assign interviewers and reviewers).</summary>
    public async Task<List<LookupUserDto>> HrDirectoryAsync(CancellationToken ct)
    {
        var list = await HrUsers.AsNoTracking().Where(u => u.IsActive)
            .OrderBy(u => u.FullName).Select(u => new { u.Id, u.FullName, u.Email, u.Position }).ToListAsync(ct);
        var perms = await PermissionsFor(list.Select(x => x.Id).ToList(), ct);
        return list.Select(u => new LookupUserDto(u.Id, u.FullName, u.Email ?? "", u.Position, perms.GetValueOrDefault(u.Id) ?? [])).ToList();
    }

    public async Task<PagedResult<AuditLogDto>> AuditLogsAsync(AuditLogQuery q, CancellationToken ct)
    {
        var query = db.AuditLogs.AsNoTracking();
        if (q.UserId != null) query = query.Where(a => a.UserId == q.UserId);
        if (q.Action.TrimToNull() is { } action) query = query.Where(a => a.Action.StartsWith(action));
        if (q.EntityType.TrimToNull() is { } et) query = query.Where(a => a.EntityType == et);
        if (q.From != null) query = query.Where(a => a.CreatedAt >= q.From);
        if (q.To != null) query = query.Where(a => a.CreatedAt <= q.To);
        if (q.Search.TrimToNull() is { } s)
            query = query.Where(a => a.Action.Contains(s) || (a.UserEmail != null && a.UserEmail.Contains(s)) || (a.Details != null && a.Details.Contains(s)));
        query = q.Desc ? query.OrderByDescending(a => a.Id) : query.OrderBy(a => a.Id);
        return await query.Select(a => new AuditLogDto(a.Id, a.UserId, a.UserEmail, a.Action, a.EntityType, a.EntityId,
            a.Details, a.IpAddress, a.CreatedAt)).ToPagedAsync(q, ct);
    }

    // ------------------------------------------------------------ settings

    public async Task<List<ApprovalStageDto>> GetStagesAsync(CancellationToken ct) =>
        await db.ApprovalStages.AsNoTracking().OrderBy(s => s.SortOrder)
            .Select(s => new ApprovalStageDto(s.Id, s.Code, s.Name, s.SortOrder, s.RequiredPermission, s.IsActive))
            .ToListAsync(ct);

    public async Task<List<ApprovalStageDto>> UpdateStagesAsync(UpdateApprovalStagesRequest req, CancellationToken ct)
    {
        var stages = await db.ApprovalStages.ToListAsync(ct);
        foreach (var item in req.Stages)
        {
            var stage = stages.FirstOrDefault(s => s.Id == item.Id) ?? throw ApiException.NotFound($"Approval stage {item.Id}");
            stage.SortOrder = item.SortOrder;
            stage.IsActive = item.IsActive;
            if (item.Name.TrimToNull() is { } name) stage.Name = name;
        }
        if (!stages.Any(s => s.IsActive))
            throw ApiException.BadRequest("At least one approval stage must remain active.", "no_active_stage");
        if (stages.Select(s => s.SortOrder).Distinct().Count() != stages.Count)
            throw ApiException.BadRequest("Each approval stage needs a unique order.", "duplicate_order");
        audit.Log("admin.approval_stages_updated", nameof(ApprovalStageDefinition), null,
            string.Join("; ", stages.OrderBy(s => s.SortOrder).Select(s => $"{s.Code}:{(s.IsActive ? "on" : "off")}")));
        await db.SaveChangesAsync(ct);
        return await GetStagesAsync(ct);
    }

    public async Task<ScreeningWeightsDto> GetWeightsAsync(CancellationToken ct)
    {
        var s = await db.SystemSettings.AsNoTracking().ToDictionaryAsync(x => x.Key, x => x.Value, ct);
        int Get(string k, int d) => int.TryParse(s.GetValueOrDefault(k), out var v) ? v : d;
        return new ScreeningWeightsDto(Get(SettingKeys.WeightSkills, 50), Get(SettingKeys.WeightExperience, 25),
            Get(SettingKeys.WeightEducation, 15), Get(SettingKeys.WeightCertifications, 10));
    }

    public async Task<ScreeningWeightsDto> UpdateWeightsAsync(UpdateScreeningWeightsRequest req, CancellationToken ct)
    {
        if (req.Skills + req.Experience + req.Education + req.Certifications != 100)
            throw ApiException.Validation("weights", "Screening weights must add up to 100.");
        await SetSettingAsync(SettingKeys.WeightSkills, req.Skills, ct);
        await SetSettingAsync(SettingKeys.WeightExperience, req.Experience, ct);
        await SetSettingAsync(SettingKeys.WeightEducation, req.Education, ct);
        await SetSettingAsync(SettingKeys.WeightCertifications, req.Certifications, ct);
        audit.Log("admin.screening_weights_updated", nameof(SystemSetting), null,
            $"skills={req.Skills}; experience={req.Experience}; education={req.Education}; certifications={req.Certifications}");
        await db.SaveChangesAsync(ct);
        return await GetWeightsAsync(ct);
    }

    private async Task SetSettingAsync(string key, int value, CancellationToken ct)
    {
        var setting = await db.SystemSettings.FindAsync([key], ct);
        if (setting == null) db.SystemSettings.Add(setting = new SystemSetting { Key = key });
        setting.Value = value.ToString();
        setting.UpdatedAt = DateTime.UtcNow;
        setting.UpdatedById = current.Id;
    }

    // ------------------------------------------------------------ helpers

    private async Task<AppUser> FindHrAsync(int id, CancellationToken ct) =>
        await HrUsers.FirstOrDefaultAsync(u => u.Id == id, ct) ?? throw ApiException.NotFound("HR account");

    private async Task EnsureDepartmentAsync(int? departmentId, CancellationToken ct)
    {
        if (departmentId != null && !await db.Departments.AnyAsync(d => d.Id == departmentId && d.IsActive, ct))
            throw ApiException.Validation("departmentId", "Department does not exist or is inactive.");
    }

    private static List<string> ValidatePermissions(IEnumerable<string>? requested)
    {
        var list = (requested ?? []).Distinct().ToList();
        var invalid = list.Where(p => !Permissions.All.Contains(p)).ToList();
        if (invalid.Count > 0)
            throw ApiException.Validation("permissions", $"Unknown permission(s): {string.Join(", ", invalid)}");
        return list;
    }

    private async Task<Dictionary<int, List<string>>> PermissionsFor(List<int> userIds, CancellationToken ct) =>
        (await db.UserClaims.AsNoTracking()
            .Where(c => userIds.Contains(c.UserId) && c.ClaimType == Permissions.ClaimType)
            .Select(c => new { c.UserId, c.ClaimValue }).ToListAsync(ct))
        .GroupBy(c => c.UserId).ToDictionary(g => g.Key, g => g.Select(c => c.ClaimValue!).Distinct().ToList());
}

/// <summary>Department management through the generic repository (simple reference data).</summary>
public class DepartmentService(IGeneric<Department> repo, AppDbContext db, IAuditService audit)
{
    public async Task<List<DepartmentDto>> ListAsync(bool includeInactive, CancellationToken ct) =>
        await repo.Query().AsNoTracking().Where(d => includeInactive || d.IsActive).OrderBy(d => d.Name)
            .Select(d => new DepartmentDto(d.Id, d.Name, d.Description, d.IsActive)).ToListAsync(ct);

    public async Task<DepartmentDto> CreateAsync(DepartmentRequest req, CancellationToken ct)
    {
        var name = req.Name.Trim();
        if (await repo.Query().AnyAsync(d => d.Name == name, ct))
            throw ApiException.Conflict("A department with this name already exists.");
        var d = new Department { Name = name, Description = req.Description.TrimToNull(), IsActive = req.IsActive };
        await repo.AddAsync(d, ct);
        await repo.SaveChangesAsync(ct);
        audit.Log("admin.department_created", nameof(Department), d.Id, name);
        await repo.SaveChangesAsync(ct);
        return new DepartmentDto(d.Id, d.Name, d.Description, d.IsActive);
    }

    public async Task<DepartmentDto> UpdateAsync(int id, DepartmentRequest req, CancellationToken ct)
    {
        var d = await repo.GetByIdAsync(id, ct) ?? throw ApiException.NotFound("Department");
        var name = req.Name.Trim();
        if (await repo.Query().AnyAsync(x => x.Name == name && x.Id != id, ct))
            throw ApiException.Conflict("A department with this name already exists.");
        d.Name = name;
        d.Description = req.Description.TrimToNull();
        d.IsActive = req.IsActive;
        audit.Log("admin.department_updated", nameof(Department), id, name);
        await repo.SaveChangesAsync(ct);
        return new DepartmentDto(d.Id, d.Name, d.Description, d.IsActive);
    }

    public async Task DeleteAsync(int id, CancellationToken ct)
    {
        var d = await repo.GetByIdAsync(id, ct) ?? throw ApiException.NotFound("Department");
        var used = await db.Jobs.AnyAsync(j => j.DepartmentId == id, ct) ||
                   await db.HiringRequests.AnyAsync(h => h.DepartmentId == id, ct) ||
                   await db.Users.AnyAsync(u => u.DepartmentId == id, ct);
        if (used) throw ApiException.Conflict("The department is in use. Deactivate it instead.", "in_use");
        repo.Remove(d);
        audit.Log("admin.department_deleted", nameof(Department), id, d.Name);
        await repo.SaveChangesAsync(ct);
    }
}
