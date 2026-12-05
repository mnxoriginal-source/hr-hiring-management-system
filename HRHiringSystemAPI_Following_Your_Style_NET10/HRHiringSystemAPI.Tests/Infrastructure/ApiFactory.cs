using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text.Json;
using System.Text.Json.Serialization;
using HRHiringSystemAPI.Data;
using HRHiringSystemAPI.DTO;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace HRHiringSystemAPI.Tests.Infrastructure;

/// <summary>
/// Hosts the real API in-process against a THROWAWAY SQL Server database (unique name per run),
/// created through the real EF migrations and dropped afterwards. No existing database is touched.
/// </summary>
public sealed class ApiFactory : WebApplicationFactory<Program>, IAsyncLifetime
{
    public static readonly string Server = Environment.GetEnvironmentVariable("HRHIRING_TEST_SQLSERVER") ?? ".";
    public string DatabaseName { get; } = $"HRHiring_Tests_{Guid.NewGuid():N}";
    public string AdminEmail => "admin@tests.local";
    /// <summary>Generated per run; never stored anywhere.</summary>
    public string AdminInitialPassword { get; } = "Init" + Convert.ToHexString(RandomNumberGenerator.GetBytes(8)) + "a1";
    public string StorageRoot { get; } = Path.Combine(Path.GetTempPath(), "hrhiring-tests-" + Guid.NewGuid().ToString("N"));

    public static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web) { Converters = { new JsonStringEnumConverter() } };

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseEnvironment("Testing");
        builder.UseSetting("ConnectionStrings:DefaultConnection",
            $"Data Source={Server};Initial Catalog={DatabaseName};Integrated Security=True;Encrypt=False;TrustServerCertificate=True");
        builder.UseSetting("Jwt:Key", Convert.ToBase64String(RandomNumberGenerator.GetBytes(48)));
        builder.UseSetting("Seed:AdminEmail", AdminEmail);
        builder.UseSetting("Seed:AdminPassword", AdminInitialPassword);
        builder.UseSetting("Email:DispatcherEnabled", "false");
        builder.UseSetting("Storage:Root", StorageRoot);
        builder.UseSetting("RateLimiting:AuthPermitPerMinute", "10000");
        builder.UseSetting("RateLimiting:UploadPermitPerMinute", "10000");
        builder.UseSetting("RateLimiting:GlobalPermitPerMinute", "100000");
    }

    public ValueTask InitializeAsync()
    {
        _ = Services; // boots the host: migrations + admin seed
        return ValueTask.CompletedTask;
    }

    public override async ValueTask DisposeAsync()
    {
        try
        {
            using var scope = Services.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            // Safety: only ever drop the uniquely named throwaway test database.
            if (db.Database.GetDbConnection().Database.StartsWith("HRHiring_Tests_", StringComparison.Ordinal))
                await db.Database.EnsureDeletedAsync();
        }
        finally
        {
            if (Directory.Exists(StorageRoot)) Directory.Delete(StorageRoot, true);
            await base.DisposeAsync();
        }
    }

    public T WithDb<T>(Func<AppDbContext, T> action)
    {
        using var scope = Services.CreateScope();
        return action(scope.ServiceProvider.GetRequiredService<AppDbContext>());
    }

    public async Task<T> WithScopeAsync<T>(Func<IServiceProvider, Task<T>> action)
    {
        using var scope = Services.CreateScope();
        return await action(scope.ServiceProvider);
    }

    public ApiClient Anonymous() => new(CreateClient(new WebApplicationFactoryClientOptions { AllowAutoRedirect = false }));

    private string? _adminPassword;

    /// <summary>Signs in the seeded admin, performing the mandatory first password change once.</summary>
    public async Task<ApiClient> AdminAsync()
    {
        var client = Anonymous();
        if (_adminPassword != null)
        {
            await client.LoginAsync(AdminEmail, _adminPassword);
            return client;
        }
        var first = await client.LoginAsync(AdminEmail, AdminInitialPassword);
        Assert.True(first.User.MustChangePassword);
        var newPassword = "Admin" + Convert.ToHexString(RandomNumberGenerator.GetBytes(6)) + "x9";
        var changed = await client.PostAsync<AuthResponse>("/api/auth/change-password",
            new ChangePasswordRequest { CurrentPassword = AdminInitialPassword, NewPassword = newPassword });
        client.UseToken(changed);
        _adminPassword = newPassword;
        return client;
    }

    /// <summary>Creates an HR user through the Admin API and returns a signed-in client (temporary password already changed).</summary>
    public async Task<(ApiClient Client, HrUserDto User)> CreateHrAsync(string name, params string[] permissions)
    {
        var admin = await AdminAsync();
        var email = $"{name.ToLowerInvariant().Replace(' ', '.')}.{Guid.NewGuid():N}"[..40] + "@tests.local";
        var temp = "Temp" + Convert.ToHexString(RandomNumberGenerator.GetBytes(5)) + "a1";
        var hr = await admin.PostAsync<HrUserDto>("/api/admin/hr-users", new CreateHrUserRequest
        {
            FullName = name, Email = email, Password = temp, Position = "Recruiter", DepartmentId = 1, Permissions = [.. permissions]
        });
        var client = Anonymous();
        await client.LoginAsync(email, temp);
        var changed = await client.PostAsync<AuthResponse>("/api/auth/change-password",
            new ChangePasswordRequest { CurrentPassword = temp, NewPassword = temp + "Z" });
        client.UseToken(changed);
        client.Password = temp + "Z";
        client.Email = email;
        return (client, hr);
    }

    public async Task<(ApiClient Client, AuthResponse Auth)> RegisterCandidateAsync(string name)
    {
        var client = Anonymous();
        var email = $"cand.{Guid.NewGuid():N}@tests.local";
        var password = "Cand" + Convert.ToHexString(RandomNumberGenerator.GetBytes(5)) + "a1";
        var auth = await client.PostAsync<AuthResponse>("/api/auth/register",
            new RegisterRequest { FullName = name, Email = email, Password = password });
        client.UseToken(auth);
        client.Email = email;
        client.Password = password;
        return (client, auth);
    }
}

[CollectionDefinition(Name)]
public class ApiCollection : ICollectionFixture<ApiFactory>
{
    public const string Name = "api";
}

/// <summary>Thin typed HTTP client that fails tests with the server's problem details on unexpected status codes.</summary>
public sealed class ApiClient(HttpClient http)
{
    public HttpClient Http { get; } = http;
    public string? Email { get; set; }
    public string? Password { get; set; }
    public AuthResponse? Auth { get; private set; }

    public void UseToken(AuthResponse auth)
    {
        Auth = auth;
        Http.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", auth.AccessToken);
    }

    public async Task<AuthResponse> LoginAsync(string email, string password)
    {
        var auth = await PostAsync<AuthResponse>("/api/auth/login", new LoginRequest { Email = email, Password = password });
        UseToken(auth);
        Email = email;
        Password = password;
        return auth;
    }

    public Task<HttpResponseMessage> PostRawAsync(string url, object? body = null) =>
        Http.PostAsJsonAsync(url, body ?? new { }, ApiFactory.Json);

    public Task<HttpResponseMessage> PutRawAsync(string url, object body) => Http.PutAsJsonAsync(url, body, ApiFactory.Json);

    public Task<HttpResponseMessage> GetRawAsync(string url) => Http.GetAsync(url);

    public async Task<T> GetAsync<T>(string url) => await Read<T>(await Http.GetAsync(url));
    public async Task<T> PostAsync<T>(string url, object? body = null) => await Read<T>(await PostRawAsync(url, body));
    public async Task<T> PutAsync<T>(string url, object body) => await Read<T>(await PutRawAsync(url, body));

    public async Task PostOkAsync(string url, object? body = null) => await EnsureOk(await PostRawAsync(url, body));

    public static async Task<T> Read<T>(HttpResponseMessage response)
    {
        await EnsureOk(response);
        return (await response.Content.ReadFromJsonAsync<T>(ApiFactory.Json))!;
    }

    public static async Task EnsureOk(HttpResponseMessage response)
    {
        if (response.IsSuccessStatusCode) return;
        var body = await response.Content.ReadAsStringAsync();
        Assert.Fail($"{response.RequestMessage?.Method} {response.RequestMessage?.RequestUri?.PathAndQuery} → {(int)response.StatusCode}: {body}");
    }

    public static async Task<string?> ProblemCode(HttpResponseMessage response)
    {
        var text = await response.Content.ReadAsStringAsync();
        if (string.IsNullOrWhiteSpace(text)) return null;
        using var doc = JsonDocument.Parse(text);
        return doc.RootElement.TryGetProperty("code", out var c) ? c.GetString() : null;
    }

    public async Task ExpectStatusAsync(HttpStatusCode expected, Task<HttpResponseMessage> call)
    {
        var response = await call;
        Assert.True(response.StatusCode == expected,
            $"Expected {(int)expected} but got {(int)response.StatusCode}: {await response.Content.ReadAsStringAsync()}");
    }
}
