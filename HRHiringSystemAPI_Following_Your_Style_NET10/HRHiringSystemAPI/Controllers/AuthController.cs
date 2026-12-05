using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace HRHiringSystemAPI.Controllers;

/// <summary>Authentication. Public registration creates CANDIDATE accounts only.</summary>
[ApiController]
[Route("api/auth")]
[Produces("application/json")]
public class AuthController(AuthService auth) : ControllerBase
{
    /// <summary>Register a candidate account (HR/Admin accounts cannot be self-registered).</summary>
    [HttpPost("register")]
    [AllowAnonymous, EnableRateLimiting("auth")]
    public async Task<ActionResult<AuthResponse>> Register(RegisterRequest req, CancellationToken ct) =>
        await auth.RegisterCandidateAsync(req, ct);

    [HttpPost("login")]
    [AllowAnonymous, EnableRateLimiting("auth")]
    public async Task<ActionResult<AuthResponse>> Login(LoginRequest req, CancellationToken ct) =>
        await auth.LoginAsync(req, ct);

    /// <summary>Exchange a refresh token for a new token pair (rotation; reuse revokes the session family).</summary>
    [HttpPost("refresh")]
    [AllowAnonymous, EnableRateLimiting("auth")]
    public async Task<ActionResult<AuthResponse>> Refresh(RefreshRequest req, CancellationToken ct) =>
        await auth.RefreshAsync(req.RefreshToken, ct);

    [HttpPost("logout")]
    [AllowAnonymous]
    public async Task<IActionResult> Logout(RefreshRequest req, CancellationToken ct)
    {
        await auth.LogoutAsync(req.RefreshToken, ct);
        return NoContent();
    }

    /// <summary>Revoke every session of the signed-in user.</summary>
    [HttpPost("logout-all")]
    public async Task<IActionResult> LogoutAll(CancellationToken ct)
    {
        await auth.LogoutAllAsync(ct);
        return NoContent();
    }

    [HttpGet("me")]
    public async Task<ActionResult<UserInfoDto>> Me() => await auth.MeAsync();

    [HttpPost("change-password")]
    [EnableRateLimiting("auth")]
    public async Task<ActionResult<AuthResponse>> ChangePassword(ChangePasswordRequest req, CancellationToken ct) =>
        await auth.ChangePasswordAsync(req, ct);

    /// <summary>Always returns the same response so it cannot be used to discover accounts.</summary>
    [HttpPost("forgot-password")]
    [AllowAnonymous, EnableRateLimiting("auth")]
    public async Task<ActionResult<MessageResponse>> ForgotPassword(ForgotPasswordRequest req, CancellationToken ct)
    {
        await auth.ForgotPasswordAsync(req.Email, ct);
        return new MessageResponse("If an account exists for this email, a reset link has been prepared.");
    }

    [HttpPost("reset-password")]
    [AllowAnonymous, EnableRateLimiting("auth")]
    public async Task<ActionResult<MessageResponse>> ResetPassword(ResetPasswordRequest req, CancellationToken ct)
    {
        await auth.ResetPasswordAsync(req, ct);
        return new MessageResponse("Your password has been reset. You can now sign in.");
    }
}
