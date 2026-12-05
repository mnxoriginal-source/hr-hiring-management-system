using HRHiringSystemAPI.Data;
using Microsoft.Extensions.Diagnostics.HealthChecks;

namespace HRHiringSystemAPI.Helper;

/// <summary>Reports Unhealthy when the database cannot be reached. Exposes no details.</summary>
public class DatabaseHealthCheck(AppDbContext db) : IHealthCheck
{
    public async Task<HealthCheckResult> CheckHealthAsync(HealthCheckContext context, CancellationToken ct = default) =>
        await db.Database.CanConnectAsync(ct) ? HealthCheckResult.Healthy() : HealthCheckResult.Unhealthy();
}
