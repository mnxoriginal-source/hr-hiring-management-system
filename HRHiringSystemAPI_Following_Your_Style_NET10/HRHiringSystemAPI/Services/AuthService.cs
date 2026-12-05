using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using HRHiringSystemAPI.Data;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;

namespace HRHiringSystemAPI.Services;

public class TokenService(IOptions<JwtOptions> options, AppDbContext db, UserManager<AppUser> users)
{
    private readonly JwtOptions _jwt = options.Value;

    public static string Hash(string token) =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)));

    public async Task<UserInfoDto> GetUserInfoAsync(AppUser user)
    {
        var roles = await users.GetRolesAsync(user);
        var role = roles.FirstOrDefault() ?? Roles.Candidate;
        var permissions = role == Roles.HR
            ? (await users.GetClaimsAsync(user)).Where(c => c.Type == Permissions.ClaimType).Select(c => c.Value).Distinct().ToList()
            : [];
        string? deptName = null;
        if (user.DepartmentId != null)
            deptName = await db.Departments.Where(d => d.Id == user.DepartmentId).Select(d => d.Name).FirstOrDefaultAsync();
        return new UserInfoDto(user.Id, user.FullName, user.Email ?? "", role, permissions, user.MustChangePassword,
            user.Position, user.DepartmentId, deptName);
    }

    /// <summary>Issues a short-lived access token and a new rotating refresh token (saved immediately).</summary>
    public async Task<AuthResponse> IssueAsync(AppUser user, string? ip, RefreshToken? replacing = null, CancellationToken ct = default)
    {
        var info = await GetUserInfoAsync(user);
        var now = DateTime.UtcNow;
        var accessExpires = now.AddMinutes(_jwt.AccessTokenMinutes);

        var claims = new List<Claim>
        {
            new(AppClaims.Subject, user.Id.ToString()),
            new(AppClaims.Email, user.Email ?? ""),
            new(AppClaims.Name, user.FullName),
            new(AppClaims.Role, info.Role),
            new(AppClaims.SecurityStamp, user.SecurityStamp ?? ""),
            new(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString("N"))
        };
        claims.AddRange(info.Permissions.Select(p => new Claim(Permissions.ClaimType, p)));
        if (user.MustChangePassword) claims.Add(new Claim(AppClaims.MustChangePassword, "1"));

        var descriptor = new SecurityTokenDescriptor
        {
            Subject = new ClaimsIdentity(claims),
            Issuer = _jwt.Issuer,
            Audience = _jwt.Audience,
            IssuedAt = now,
            NotBefore = now,
            Expires = accessExpires,
            SigningCredentials = new SigningCredentials(new SymmetricSecurityKey(Encoding.UTF8.GetBytes(_jwt.Key)), SecurityAlgorithms.HmacSha256)
        };
        var accessToken = new JsonWebTokenHandler().CreateToken(descriptor);

        var refreshValue = Base64UrlEncoder.Encode(RandomNumberGenerator.GetBytes(64));
        var refresh = new RefreshToken
        {
            UserId = user.Id,
            TokenHash = Hash(refreshValue),
            ExpiresAt = now.AddDays(_jwt.RefreshTokenDays),
            CreatedByIp = ip
        };
        db.RefreshTokens.Add(refresh);
        if (replacing != null)
        {
            replacing.RevokedAt = now;
            replacing.ReplacedByHash = refresh.TokenHash;
        }
        await db.SaveChangesAsync(ct);

        return new AuthResponse(accessToken, accessExpires, refreshValue, refresh.ExpiresAt, info);
    }

    public async Task RevokeAllAsync(int userId, CancellationToken ct = default)
    {
        var now = DateTime.UtcNow;
        await db.RefreshTokens.Where(t => t.UserId == userId && t.RevokedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.RevokedAt, now), ct);
    }
}

public class AuthService(
    AppDbContext db,
    UserManager<AppUser> users,
    TokenService tokens,
    IAuditService audit,
    INotificationService notifications,
    ICurrentUser current,
    IOptions<FrontendOptions> frontend,
    IOptions<EmailOptions> email,
    IHostEnvironment env,
    ILogger<AuthService> logger)
{
    private const string InvalidCredentials = "Invalid email or password.";

    public async Task<AuthResponse> RegisterCandidateAsync(RegisterRequest req, CancellationToken ct)
    {
        var emailAddress = req.Email.Trim();
        // Email is unique across ALL account types (single Identity table) — a candidate can never
        // register an address that belongs to an Admin or HR account.
        if (await users.FindByEmailAsync(emailAddress) != null)
            throw ApiException.Conflict("An account with this email already exists.", "email_taken");

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var user = new AppUser
        {
            UserName = emailAddress, Email = emailAddress, FullName = req.FullName.Trim(),
            PhoneNumber = req.Phone.TrimToNull()
        };
        IdentityErrors.ThrowIfFailed(await users.CreateAsync(user, req.Password));
        IdentityErrors.ThrowIfFailed(await users.AddToRoleAsync(user, Roles.Candidate));
        db.CandidateProfiles.Add(new CandidateProfile { UserId = user.Id, Phone = req.Phone.TrimToNull() });
        await notifications.NotifyAsync(user.Id, NotificationType.Account, "Welcome to HR Hiring",
            "Your candidate account was created successfully. Complete your profile and upload your CV to start applying.",
            "/candidate/profile", true, ct);
        audit.Log("auth.register", nameof(AppUser), user.Id, userId: user.Id, userEmail: user.Email);
        await db.SaveChangesAsync(ct);
        var result = await tokens.IssueAsync(user, current.IpAddress, ct: ct);
        await tx.CommitAsync(ct);
        return result;
    }

    public async Task<AuthResponse> LoginAsync(LoginRequest req, CancellationToken ct)
    {
        var user = await users.FindByEmailAsync(req.Email.Trim());
        if (user == null || user.IsDeleted)
        {
            // Same work as a real check, to reduce user-enumeration via timing.
            users.PasswordHasher.VerifyHashedPassword(new AppUser(), DummyHash.Value, req.Password);
            throw ApiException.Unauthorized(InvalidCredentials, "invalid_credentials");
        }

        if (await users.IsLockedOutAsync(user))
            throw ApiException.Unauthorized("Too many failed sign-in attempts. Try again in a few minutes.", "account_locked");

        if (!await users.CheckPasswordAsync(user, req.Password))
        {
            await users.AccessFailedAsync(user);
            audit.Log("auth.login_failed", nameof(AppUser), user.Id, userId: user.Id, userEmail: user.Email);
            await db.SaveChangesAsync(ct);
            throw ApiException.Unauthorized(InvalidCredentials, "invalid_credentials");
        }

        if (!user.IsActive)
            throw ApiException.Unauthorized("This account has been deactivated. Contact your administrator.", "account_inactive");

        await users.ResetAccessFailedCountAsync(user);
        user.LastLoginAt = DateTime.UtcNow;
        audit.Log("auth.login", nameof(AppUser), user.Id, userId: user.Id, userEmail: user.Email);
        await users.UpdateAsync(user);
        return await tokens.IssueAsync(user, current.IpAddress, ct: ct);
    }

    public async Task<AuthResponse> RefreshAsync(string refreshToken, CancellationToken ct)
    {
        var hash = TokenService.Hash(refreshToken);
        var stored = await db.RefreshTokens.Include(t => t.User).FirstOrDefaultAsync(t => t.TokenHash == hash, ct);
        var now = DateTime.UtcNow;
        if (stored?.User == null)
            throw ApiException.Unauthorized("Session expired. Please sign in again.", "invalid_refresh_token");

        if (stored.RevokedAt != null)
        {
            if (stored.ReplacedByHash != null)
            {
                // A rotated token was presented again: possible theft. Revoke the whole session family.
                await tokens.RevokeAllAsync(stored.UserId, ct);
                audit.Log("auth.refresh_reuse_detected", nameof(AppUser), stored.UserId, userId: stored.UserId, userEmail: stored.User.Email);
                await db.SaveChangesAsync(ct);
            }
            throw ApiException.Unauthorized("Session expired. Please sign in again.", "invalid_refresh_token");
        }
        if (!stored.IsActive(now) || !stored.User.IsActive || stored.User.IsDeleted)
            throw ApiException.Unauthorized("Session expired. Please sign in again.", "invalid_refresh_token");

        return await tokens.IssueAsync(stored.User, current.IpAddress, stored, ct);
    }

    public async Task LogoutAsync(string refreshToken, CancellationToken ct)
    {
        var hash = TokenService.Hash(refreshToken);
        var stored = await db.RefreshTokens.FirstOrDefaultAsync(t => t.TokenHash == hash && t.RevokedAt == null, ct);
        if (stored == null) return;
        if (current.IdOrNull is { } uid && uid != stored.UserId) return; // never revoke someone else's session
        stored.RevokedAt = DateTime.UtcNow;
        audit.Log("auth.logout", nameof(AppUser), stored.UserId, userId: stored.UserId);
        await db.SaveChangesAsync(ct);
    }

    public async Task LogoutAllAsync(CancellationToken ct)
    {
        var user = await users.FindByIdAsync(current.Id.ToString()) ?? throw ApiException.NotFound("User");
        await tokens.RevokeAllAsync(user.Id, ct);
        await users.UpdateSecurityStampAsync(user); // invalidates outstanding access tokens
        audit.Log("auth.logout_all", nameof(AppUser), user.Id);
        await db.SaveChangesAsync(ct);
    }

    public async Task<UserInfoDto> MeAsync()
    {
        var user = await users.FindByIdAsync(current.Id.ToString()) ?? throw ApiException.NotFound("User");
        return await tokens.GetUserInfoAsync(user);
    }

    public async Task<AuthResponse> ChangePasswordAsync(ChangePasswordRequest req, CancellationToken ct)
    {
        var user = await users.FindByIdAsync(current.Id.ToString()) ?? throw ApiException.NotFound("User");
        if (req.CurrentPassword == req.NewPassword)
            throw ApiException.Validation("newPassword", "The new password must be different from the current password.");
        var result = await users.ChangePasswordAsync(user, req.CurrentPassword, req.NewPassword);
        if (!result.Succeeded && result.Errors.Any(e => e.Code == "PasswordMismatch"))
            throw ApiException.Validation("currentPassword", "The current password is incorrect.");
        IdentityErrors.ThrowIfFailed(result);

        user.MustChangePassword = false;
        await users.UpdateAsync(user);
        await tokens.RevokeAllAsync(user.Id, ct);
        audit.Log("auth.password_changed", nameof(AppUser), user.Id);
        await db.SaveChangesAsync(ct);
        return await tokens.IssueAsync(user, current.IpAddress, ct: ct);
    }

    public async Task ForgotPasswordAsync(string emailAddress, CancellationToken ct)
    {
        var user = await users.FindByEmailAsync(emailAddress.Trim());
        if (user == null || !user.IsActive || user.IsDeleted) return; // same response either way

        var token = await users.GeneratePasswordResetTokenAsync(user);
        var link = $"{frontend.Value.BaseUrl.TrimEnd('/')}/#/reset-password?email={Uri.EscapeDataString(user.Email!)}&token={Uri.EscapeDataString(token)}";
        notifications.QueueEmail(user.Email!, "Reset your password",
            $"Hello {user.FullName},\n\nUse the link below to reset your password. It expires in 1 day.\n{link}\n\n" +
            $"If you did not request this, you can ignore this email.\n\nReset code (if the link does not open the app):\n{token}");
        audit.Log("auth.password_reset_requested", nameof(AppUser), user.Id, userId: user.Id, userEmail: user.Email);
        await db.SaveChangesAsync(ct);

        if (!email.Value.IsConfigured && env.IsDevelopment())
            logger.LogWarning("DEVELOPMENT ONLY - no SMTP configured. Password reset link for {Email}: {Link}", user.Email, link);
    }

    public async Task ResetPasswordAsync(ResetPasswordRequest req, CancellationToken ct)
    {
        var user = await users.FindByEmailAsync(req.Email.Trim());
        if (user == null || !user.IsActive || user.IsDeleted)
            throw ApiException.BadRequest("The reset link is invalid or has expired.", "invalid_reset_token");

        var result = await users.ResetPasswordAsync(user, req.Token, req.NewPassword);
        if (!result.Succeeded && result.Errors.Any(e => e.Code == "InvalidToken"))
            throw ApiException.BadRequest("The reset link is invalid or has expired.", "invalid_reset_token");
        IdentityErrors.ThrowIfFailed(result);

        user.MustChangePassword = false;
        await users.UpdateAsync(user);
        await users.ResetAccessFailedCountAsync(user);
        await tokens.RevokeAllAsync(user.Id, ct);
        audit.Log("auth.password_reset", nameof(AppUser), user.Id, userId: user.Id, userEmail: user.Email);
        await db.SaveChangesAsync(ct);
    }

    private static class DummyHash
    {
        public static readonly string Value = new PasswordHasher<AppUser>().HashPassword(new AppUser(), Guid.NewGuid().ToString());
    }
}

public static class IdentityErrors
{
    public static void ThrowIfFailed(IdentityResult result)
    {
        if (result.Succeeded) return;
        if (result.Errors.Any(e => e.Code is "DuplicateEmail" or "DuplicateUserName"))
            throw ApiException.Conflict("An account with this email already exists.", "email_taken");
        var errors = result.Errors
            .GroupBy(e => e.Code.StartsWith("Password") ? "password" : "account")
            .ToDictionary(g => g.Key, g => g.Select(e => e.Description).ToArray());
        throw new ApiException(400, "validation_failed", string.Join(" ", result.Errors.Select(e => e.Description)), errors);
    }
}
