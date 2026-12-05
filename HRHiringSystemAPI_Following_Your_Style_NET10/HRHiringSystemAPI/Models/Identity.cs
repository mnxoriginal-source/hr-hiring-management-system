using Microsoft.AspNetCore.Identity;

namespace HRHiringSystemAPI.Models;

/// <summary>
/// Single user table for Admin, HR and Candidate accounts (ASP.NET Core Identity).
/// Replaces the former separate Admins/HRs/Applicants tables, which caused overlapping
/// IDs and cross-table email collisions (account shadowing).
/// </summary>
public class AppUser : IdentityUser<int>
{
    public string FullName { get; set; } = "";
    public bool IsActive { get; set; } = true;

    /// <summary>Set for accounts created with a temporary password (seeded admin, HR created by Admin).</summary>
    public bool MustChangePassword { get; set; }

    /// <summary>Set when a candidate deleted their account; personal data is anonymized.</summary>
    public bool IsDeleted { get; set; }

    /// <summary>HR job title, e.g. "Talent Acquisition Specialist".</summary>
    public string? Position { get; set; }
    public int? DepartmentId { get; set; }
    public Department? Department { get; set; }

    public int? CreatedById { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? LastLoginAt { get; set; }

    public CandidateProfile? CandidateProfile { get; set; }
}

public class AppRole : IdentityRole<int>
{
    public AppRole() { }
    public AppRole(string name) : base(name) { }
}

public static class Roles
{
    public const string Admin = "Admin";
    public const string HR = "HR";
    public const string Candidate = "Candidate";
    public const string HrOrAdmin = Admin + "," + HR;
}

/// <summary>
/// Fine-grained permissions granted to HR users (stored as Identity user claims).
/// OD and Training are workflow responsibilities, not separate account types.
/// </summary>
public static class Permissions
{
    public const string ClaimType = "permission";
    public const string ReviewOD = "HiringRequests.ReviewOD";
    public const string ReviewTraining = "HiringRequests.ReviewTraining";
    public const string FinalApprove = "HiringRequests.FinalApprove";

    public static readonly string[] All = [ReviewOD, ReviewTraining, FinalApprove];
}

/// <summary>Refresh token (only a SHA-256 hash is stored). Rotated on every use.</summary>
public class RefreshToken
{
    public int Id { get; set; }
    public int UserId { get; set; }
    public AppUser? User { get; set; }
    public string TokenHash { get; set; } = "";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime ExpiresAt { get; set; }
    public DateTime? RevokedAt { get; set; }
    public string? ReplacedByHash { get; set; }
    public string? CreatedByIp { get; set; }

    public bool IsActive(DateTime now) => RevokedAt == null && ExpiresAt > now;
}
