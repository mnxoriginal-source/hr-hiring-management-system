using System.ComponentModel.DataAnnotations;
using HRHiringSystemAPI.Helper;

namespace HRHiringSystemAPI.DTO;

// ---------------------------------------------------------------- Auth

public class RegisterRequest
{
    [Required, StringLength(150, MinimumLength = 2)] public string FullName { get; set; } = "";
    [Required, EmailAddress, MaxLength(256)] public string Email { get; set; } = "";
    [Required, StringLength(128, MinimumLength = 8)] public string Password { get; set; } = "";
    [Phone, MaxLength(30)] public string? Phone { get; set; }
}

public class LoginRequest
{
    [Required, EmailAddress, MaxLength(256)] public string Email { get; set; } = "";
    [Required, MaxLength(128)] public string Password { get; set; } = "";
}

public class RefreshRequest
{
    [Required, MaxLength(200)] public string RefreshToken { get; set; } = "";
}

public class ForgotPasswordRequest
{
    [Required, EmailAddress, MaxLength(256)] public string Email { get; set; } = "";
}

public class ResetPasswordRequest
{
    [Required, EmailAddress, MaxLength(256)] public string Email { get; set; } = "";
    [Required, MaxLength(2000)] public string Token { get; set; } = "";
    [Required, StringLength(128, MinimumLength = 8)] public string NewPassword { get; set; } = "";
}

public class ChangePasswordRequest
{
    [Required, MaxLength(128)] public string CurrentPassword { get; set; } = "";
    [Required, StringLength(128, MinimumLength = 8)] public string NewPassword { get; set; } = "";
}

public record UserInfoDto(
    int Id, string FullName, string Email, string Role, IReadOnlyList<string> Permissions,
    bool MustChangePassword, string? Position, int? DepartmentId, string? DepartmentName);

public record AuthResponse(
    string AccessToken, DateTime AccessTokenExpiresAt,
    string RefreshToken, DateTime RefreshTokenExpiresAt,
    UserInfoDto User);

public record MessageResponse(string Message);

// ---------------------------------------------------------------- Admin: HR accounts

public class HrUserQuery : PageQuery
{
    public bool? IsActive { get; set; }
    public int? DepartmentId { get; set; }
}

public record HrUserDto(
    int Id, string FullName, string Email, string? Phone, string? Position,
    int? DepartmentId, string? DepartmentName, bool IsActive, bool MustChangePassword,
    IReadOnlyList<string> Permissions, DateTime CreatedAt, DateTime? LastLoginAt);

public class CreateHrUserRequest
{
    [Required, StringLength(150, MinimumLength = 2)] public string FullName { get; set; } = "";
    [Required, EmailAddress, MaxLength(256)] public string Email { get; set; } = "";
    /// <summary>Initial password handed to the HR user; they must change it at first login.</summary>
    [Required, StringLength(128, MinimumLength = 8)] public string Password { get; set; } = "";
    [Phone, MaxLength(30)] public string? Phone { get; set; }
    [MaxLength(150)] public string? Position { get; set; }
    public int? DepartmentId { get; set; }
    public List<string> Permissions { get; set; } = [];
}

public class UpdateHrUserRequest
{
    [Required, StringLength(150, MinimumLength = 2)] public string FullName { get; set; } = "";
    [Required, EmailAddress, MaxLength(256)] public string Email { get; set; } = "";
    [Phone, MaxLength(30)] public string? Phone { get; set; }
    [MaxLength(150)] public string? Position { get; set; }
    public int? DepartmentId { get; set; }
    public List<string> Permissions { get; set; } = [];
}

public class AdminResetPasswordRequest
{
    [Required, StringLength(128, MinimumLength = 8)] public string NewPassword { get; set; } = "";
}

public record LookupUserDto(int Id, string FullName, string Email, string? Position, IReadOnlyList<string> Permissions);

// ---------------------------------------------------------------- Admin: audit & settings

public class AuditLogQuery : PageQuery
{
    public int? UserId { get; set; }
    [MaxLength(100)] public string? Action { get; set; }
    [MaxLength(100)] public string? EntityType { get; set; }
    public DateTime? From { get; set; }
    public DateTime? To { get; set; }
}

public record AuditLogDto(long Id, int? UserId, string? UserEmail, string Action, string? EntityType,
    string? EntityId, string? Details, string? IpAddress, DateTime CreatedAt);

public record ApprovalStageDto(int Id, string Code, string Name, int SortOrder, string RequiredPermission, bool IsActive);

public class UpdateApprovalStageItem
{
    [Range(1, int.MaxValue)] public int Id { get; set; }
    [Range(1, 100)] public int SortOrder { get; set; }
    public bool IsActive { get; set; }
    [StringLength(100, MinimumLength = 2)] public string? Name { get; set; }
}

public class UpdateApprovalStagesRequest
{
    [Required, MinLength(1)] public List<UpdateApprovalStageItem> Stages { get; set; } = [];
}

public record ScreeningWeightsDto(int Skills, int Experience, int Education, int Certifications);

public class UpdateScreeningWeightsRequest
{
    [Range(0, 100)] public int Skills { get; set; }
    [Range(0, 100)] public int Experience { get; set; }
    [Range(0, 100)] public int Education { get; set; }
    [Range(0, 100)] public int Certifications { get; set; }
}

public record DepartmentDto(int Id, string Name, string? Description, bool IsActive);

public class DepartmentRequest
{
    [Required, StringLength(100, MinimumLength = 2)] public string Name { get; set; } = "";
    [MaxLength(500)] public string? Description { get; set; }
    public bool IsActive { get; set; } = true;
}

// ---------------------------------------------------------------- Notifications

public record NotificationDto(int Id, string Type, string Title, string Message, string? Link, bool IsRead, DateTime CreatedAt);

public record UnreadCountDto(int Count);
