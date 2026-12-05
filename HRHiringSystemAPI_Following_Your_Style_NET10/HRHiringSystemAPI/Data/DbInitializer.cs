using HRHiringSystemAPI.Models;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace HRHiringSystemAPI.Data;

/// <summary>
/// Applies EF Core migrations (never EnsureCreated, never drops data) and creates the first
/// Admin account from configuration (<c>Seed:AdminEmail</c> / <c>Seed:AdminPassword</c>, e.g. user-secrets
/// or environment variables). No credentials are hard-coded. The seeded admin must change the password
/// at first sign-in.
/// </summary>
public static class DbInitializer
{
    public static async Task InitializeAsync(IServiceProvider services, IConfiguration config, ILogger logger)
    {
        using var scope = services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();

        if (config.GetValue("Database:ApplyMigrationsOnStartup", true))
        {
            var pending = (await db.Database.GetPendingMigrationsAsync()).ToList();
            if (pending.Count > 0) logger.LogInformation("Applying {Count} database migration(s): {Names}", pending.Count, string.Join(", ", pending));
            await db.Database.MigrateAsync();
        }

        var users = scope.ServiceProvider.GetRequiredService<UserManager<AppUser>>();
        if ((await users.GetUsersInRoleAsync(Roles.Admin)).Count > 0) return;

        var email = config["Seed:AdminEmail"];
        var password = config["Seed:AdminPassword"];
        if (string.IsNullOrWhiteSpace(email) || string.IsNullOrWhiteSpace(password))
        {
            logger.LogWarning("No Admin account exists and Seed:AdminEmail / Seed:AdminPassword are not configured. " +
                              "Set them (user-secrets or environment variables) and restart to create the first Admin.");
            return;
        }

        var existing = await users.FindByEmailAsync(email);
        if (existing != null)
        {
            // Never silently promote an existing (e.g. candidate) account to Admin.
            logger.LogError("Cannot seed Admin: the email {Email} already belongs to another account.", email);
            return;
        }

        var admin = new AppUser
        {
            UserName = email, Email = email, EmailConfirmed = true, FullName = config["Seed:AdminName"] ?? "System Administrator",
            MustChangePassword = true, IsActive = true
        };
        var result = await users.CreateAsync(admin, password);
        if (!result.Succeeded)
        {
            logger.LogError("Admin seeding failed: {Errors}", string.Join("; ", result.Errors.Select(e => e.Description)));
            return;
        }
        await users.AddToRoleAsync(admin, Roles.Admin);
        logger.LogInformation("Seeded the first Admin account {Email}. The password must be changed at first sign-in.", email);
    }
}
