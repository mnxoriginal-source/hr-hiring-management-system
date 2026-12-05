using System.Security.Claims;
using HRHiringSystemAPI.Models;

namespace HRHiringSystemAPI.Helper;

public static class AppClaims
{
    public const string Subject = "sub";
    public const string Email = "email";
    public const string Name = "name";
    public const string Role = "role";
    public const string SecurityStamp = "sstamp";
    public const string MustChangePassword = "pwd_change";
}

/// <summary>
/// Identity of the caller, taken ONLY from the validated JWT. Client-supplied user IDs
/// are never used to decide ownership.
/// </summary>
public interface ICurrentUser
{
    bool IsAuthenticated { get; }
    int Id { get; }
    int? IdOrNull { get; }
    string? Email { get; }
    string? Role { get; }
    bool IsAdmin { get; }
    bool IsHr { get; }
    bool IsCandidate { get; }
    bool HasPermission(string permission);
    string? IpAddress { get; }
}

public class CurrentUser(IHttpContextAccessor accessor) : ICurrentUser
{
    private ClaimsPrincipal? Principal => accessor.HttpContext?.User;

    public bool IsAuthenticated => Principal?.Identity?.IsAuthenticated == true;

    public int? IdOrNull => int.TryParse(Principal?.FindFirstValue(AppClaims.Subject), out var id) ? id : null;

    public int Id => IdOrNull ?? throw ApiException.Unauthorized("Authentication is required.");

    public string? Email => Principal?.FindFirstValue(AppClaims.Email);
    public string? Role => Principal?.FindFirstValue(AppClaims.Role);
    public bool IsAdmin => Role == Roles.Admin;
    public bool IsHr => Role == Roles.HR;
    public bool IsCandidate => Role == Roles.Candidate;

    public bool HasPermission(string permission) =>
        Principal?.HasClaim(Permissions.ClaimType, permission) == true;

    public string? IpAddress => accessor.HttpContext?.Connection.RemoteIpAddress?.ToString();
}
