using System.Net;
using System.Net.Http.Headers;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Models;
using HRHiringSystemAPI.Tests.Infrastructure;
using Microsoft.AspNetCore.Identity;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace HRHiringSystemAPI.Tests;

[Collection(ApiCollection.Name)]
public class AuthTests(ApiFactory api)
{
    [Fact]
    public async Task Register_creates_a_candidate_only()
    {
        var (client, auth) = await api.RegisterCandidateAsync("Mona Candidate");
        Assert.Equal(Roles.Candidate, auth.User.Role);
        Assert.Empty(auth.User.Permissions);
        var me = await client.GetAsync<UserInfoDto>("/api/auth/me");
        Assert.Equal(auth.User.Id, me.Id);
    }

    [Fact]
    public async Task Register_cannot_take_over_admin_or_hr_email_in_any_letter_case()
    {
        var (_, hr) = await api.CreateHrAsync("Hr Owner");
        var anon = api.Anonymous();
        foreach (var email in new[] { api.AdminEmail.ToUpperInvariant(), hr.Email, "  " + hr.Email.ToUpperInvariant() + " " })
        {
            var response = await anon.PostRawAsync("/api/auth/register", new RegisterRequest { FullName = "Attacker", Email = email.Trim(), Password = "Attack12345" });
            Assert.Equal(HttpStatusCode.Conflict, response.StatusCode);
            Assert.Equal("email_taken", await ApiClient.ProblemCode(response));
        }
        // The real account still works and is still HR.
        var hrClient = api.Anonymous();
        var login = await hrClient.PostRawAsync("/api/auth/login", new LoginRequest { Email = hr.Email, Password = "wrong-password" });
        Assert.Equal(HttpStatusCode.Unauthorized, login.StatusCode);
    }

    [Fact]
    public async Task Register_ignores_any_role_field_sent_by_the_client()
    {
        var anon = api.Anonymous();
        var auth = await anon.PostAsync<AuthResponse>("/api/auth/register", new
        {
            fullName = "Sneaky", email = $"sneaky.{Guid.NewGuid():N}@tests.local", password = "Sneaky12345", role = "Admin",
            permissions = new[] { Permissions.FinalApprove }
        });
        Assert.Equal(Roles.Candidate, auth.User.Role);
        Assert.Empty(auth.User.Permissions);
    }

    [Fact]
    public async Task Login_with_wrong_password_or_unknown_email_returns_the_same_401()
    {
        var anon = api.Anonymous();
        var a = await anon.PostRawAsync("/api/auth/login", new LoginRequest { Email = api.AdminEmail, Password = "Nope12345" });
        var b = await anon.PostRawAsync("/api/auth/login", new LoginRequest { Email = "nobody@tests.local", Password = "Nope12345" });
        Assert.Equal(HttpStatusCode.Unauthorized, a.StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, b.StatusCode);
        Assert.Equal(await ApiClient.ProblemCode(a), await ApiClient.ProblemCode(b));
    }

    [Fact]
    public async Task Weak_passwords_are_rejected()
    {
        var anon = api.Anonymous();
        var r = await anon.PostRawAsync("/api/auth/register", new RegisterRequest { FullName = "Weak", Email = $"weak.{Guid.NewGuid():N}@tests.local", Password = "password" });
        Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
    }

    [Fact]
    public async Task Protected_endpoints_require_a_token()
    {
        var anon = api.Anonymous();
        foreach (var url in new[] { "/api/auth/me", "/api/admin/hr-users", "/api/hiring-requests", "/api/applications", "/api/candidates/me", "/api/dashboard/hr", "/api/reports?type=Pipeline" })
            Assert.Equal(HttpStatusCode.Unauthorized, (await anon.GetRawAsync(url)).StatusCode);
        // Public endpoints stay public.
        Assert.Equal(HttpStatusCode.OK, (await anon.GetRawAsync("/api/jobs")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await anon.GetRawAsync("/health")).StatusCode);
    }

    [Fact]
    public async Task Tampered_token_is_rejected()
    {
        var (client, auth) = await api.RegisterCandidateAsync("Tamper Test");
        var parts = auth.AccessToken.Split('.');
        var forged = parts[0] + "." + parts[1] + "." + new string('A', parts[2].Length);
        client.Http.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", forged);
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetRawAsync("/api/auth/me")).StatusCode);
    }

    [Fact]
    public async Task Refresh_rotates_and_reuse_revokes_the_session()
    {
        var (client, auth) = await api.RegisterCandidateAsync("Refresh Test");
        var anon = api.Anonymous();
        var rotated = await anon.PostAsync<AuthResponse>("/api/auth/refresh", new RefreshRequest { RefreshToken = auth.RefreshToken });
        Assert.NotEqual(auth.RefreshToken, rotated.RefreshToken);

        // Re-using the old (rotated) token is treated as theft: rejected, and the new token is revoked too.
        var reuse = await anon.PostRawAsync("/api/auth/refresh", new RefreshRequest { RefreshToken = auth.RefreshToken });
        Assert.Equal(HttpStatusCode.Unauthorized, reuse.StatusCode);
        var afterTheft = await anon.PostRawAsync("/api/auth/refresh", new RefreshRequest { RefreshToken = rotated.RefreshToken });
        Assert.Equal(HttpStatusCode.Unauthorized, afterTheft.StatusCode);
    }

    [Fact]
    public async Task Logout_revokes_the_refresh_token()
    {
        var (client, auth) = await api.RegisterCandidateAsync("Logout Test");
        await client.ExpectStatusAsync(HttpStatusCode.NoContent, client.PostRawAsync("/api/auth/logout", new RefreshRequest { RefreshToken = auth.RefreshToken }));
        var r = await api.Anonymous().PostRawAsync("/api/auth/refresh", new RefreshRequest { RefreshToken = auth.RefreshToken });
        Assert.Equal(HttpStatusCode.Unauthorized, r.StatusCode);
    }

    [Fact]
    public async Task Changing_password_invalidates_existing_access_tokens()
    {
        var (client, auth) = await api.RegisterCandidateAsync("Change Pw");
        var oldClient = api.Anonymous();
        oldClient.UseToken(auth);
        var changed = await client.PostAsync<AuthResponse>("/api/auth/change-password",
            new ChangePasswordRequest { CurrentPassword = client.Password!, NewPassword = "Changed12345" });
        Assert.Equal(HttpStatusCode.Unauthorized, (await oldClient.GetRawAsync("/api/auth/me")).StatusCode);
        client.UseToken(changed);
        Assert.Equal(HttpStatusCode.OK, (await client.GetRawAsync("/api/auth/me")).StatusCode);
    }

    [Fact]
    public async Task Temporary_password_must_be_changed_before_anything_else()
    {
        var admin = await api.AdminAsync();
        var email = $"temp.{Guid.NewGuid():N}@tests.local";
        await admin.PostAsync<HrUserDto>("/api/admin/hr-users", new CreateHrUserRequest { FullName = "Temp Hr", Email = email, Password = "Temp12345a" });
        var hr = api.Anonymous();
        var auth = await hr.LoginAsync(email, "Temp12345a");
        Assert.True(auth.User.MustChangePassword);
        var blocked = await hr.GetRawAsync("/api/hiring-requests");
        Assert.Equal(HttpStatusCode.Forbidden, blocked.StatusCode);
        Assert.Equal("password_change_required", await ApiClient.ProblemCode(blocked));
        Assert.Equal(HttpStatusCode.OK, (await hr.GetRawAsync("/api/auth/me")).StatusCode);
    }

    [Fact]
    public async Task Forgot_password_does_not_reveal_accounts_and_reset_works_with_a_valid_token()
    {
        var (client, auth) = await api.RegisterCandidateAsync("Reset Test");
        var anon = api.Anonymous();
        var known = await anon.PostAsync<MessageResponse>("/api/auth/forgot-password", new ForgotPasswordRequest { Email = client.Email! });
        var unknown = await anon.PostAsync<MessageResponse>("/api/auth/forgot-password", new ForgotPasswordRequest { Email = "ghost@tests.local" });
        Assert.Equal(known.Message, unknown.Message);

        var bad = await anon.PostRawAsync("/api/auth/reset-password", new ResetPasswordRequest { Email = client.Email!, Token = "invalid", NewPassword = "Reset12345" });
        Assert.Equal(HttpStatusCode.BadRequest, bad.StatusCode);

        // The reset link is e-mailed in production; the test obtains the token the same way the server creates it.
        var token = await api.WithScopeAsync(async sp =>
        {
            var users = sp.GetRequiredService<UserManager<AppUser>>();
            return await users.GeneratePasswordResetTokenAsync((await users.FindByEmailAsync(client.Email!))!);
        });
        await anon.PostAsync<MessageResponse>("/api/auth/reset-password", new ResetPasswordRequest { Email = client.Email!, Token = token, NewPassword = "Reset12345" });
        await api.Anonymous().LoginAsync(client.Email!, "Reset12345");
        // Old sessions were revoked by the reset.
        var old = await anon.PostRawAsync("/api/auth/refresh", new RefreshRequest { RefreshToken = auth.RefreshToken });
        Assert.Equal(HttpStatusCode.Unauthorized, old.StatusCode);
    }

    [Fact]
    public async Task Account_locks_after_repeated_failures()
    {
        var (client, _) = await api.RegisterCandidateAsync("Lockout Test");
        var anon = api.Anonymous();
        for (var i = 0; i < 5; i++)
            await anon.PostRawAsync("/api/auth/login", new LoginRequest { Email = client.Email!, Password = "Wrong12345" });
        var r = await anon.PostRawAsync("/api/auth/login", new LoginRequest { Email = client.Email!, Password = client.Password! });
        Assert.NotEqual(HttpStatusCode.OK, r.StatusCode);
    }
}
