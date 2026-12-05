using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Serialization;
using System.Threading.RateLimiting;
using HRHiringSystemAPI.Data;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using HRHiringSystemAPI.Repo;
using HRHiringSystemAPI.Services;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using Microsoft.OpenApi.Models;

var builder = WebApplication.CreateBuilder(args);
var config = builder.Configuration;
var env = builder.Environment;

// ------------------------------------------------------------------ options
builder.Services.Configure<JwtOptions>(config.GetSection("Jwt"));
builder.Services.Configure<StorageOptions>(config.GetSection("Storage"));
builder.Services.Configure<EmailOptions>(config.GetSection("Email"));
builder.Services.Configure<FrontendOptions>(config.GetSection("Frontend"));

// The signing key must come from configuration (user-secrets / environment). Outside Development a
// missing or short key stops the application; in Development an ephemeral key is generated (tokens
// then do not survive a restart) and a warning is logged.
var jwtKey = config["Jwt:Key"];
var ephemeralKey = false;
if (string.IsNullOrWhiteSpace(jwtKey) || Encoding.UTF8.GetByteCount(jwtKey) < 32)
{
    if (!env.IsDevelopment() && !env.IsEnvironment("Testing"))
        throw new InvalidOperationException("Jwt:Key is missing or shorter than 32 bytes. Configure it with an environment variable or a secret store.");
    jwtKey = Convert.ToBase64String(RandomNumberGenerator.GetBytes(48));
    ephemeralKey = true;
}
builder.Services.PostConfigure<JwtOptions>(o => o.Key = jwtKey);
var jwtIssuer = config["Jwt:Issuer"] ?? "HRHiringSystemAPI";
var jwtAudience = config["Jwt:Audience"] ?? "HRHiringSystemClient";

// ------------------------------------------------------------------ data & identity
var connection = config.GetConnectionString("DefaultConnection")
                 ?? throw new InvalidOperationException("ConnectionStrings:DefaultConnection is not configured.");
builder.Services.AddDbContext<AppDbContext>(o => o.UseSqlServer(connection));

builder.Services.AddIdentityCore<AppUser>(o =>
    {
        o.User.RequireUniqueEmail = true;
        o.Password.RequiredLength = 8;
        o.Password.RequireDigit = true;
        o.Password.RequireLowercase = true;
        o.Password.RequireUppercase = true;
        o.Password.RequireNonAlphanumeric = false;
        o.Lockout.AllowedForNewUsers = true;
        o.Lockout.MaxFailedAccessAttempts = 5;
        o.Lockout.DefaultLockoutTimeSpan = TimeSpan.FromMinutes(15);
    })
    .AddRoles<AppRole>()
    .AddEntityFrameworkStores<AppDbContext>()
    .AddDefaultTokenProviders();
builder.Services.Configure<DataProtectionTokenProviderOptions>(o => o.TokenLifespan = TimeSpan.FromHours(2));

// ------------------------------------------------------------------ authentication & authorization
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(o =>
    {
        o.MapInboundClaims = false;
        o.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true, ValidIssuer = jwtIssuer,
            ValidateAudience = true, ValidAudience = jwtAudience,
            ValidateIssuerSigningKey = true, IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey)),
            ValidateLifetime = true, ClockSkew = TimeSpan.FromSeconds(30),
            NameClaimType = AppClaims.Name, RoleClaimType = AppClaims.Role
        };
        o.Events = new JwtBearerEvents
        {
            // Revocation: a token is rejected as soon as the user is deactivated/deleted or their
            // security stamp changes (password change/reset, logout-all, role/permission changes).
            OnTokenValidated = async ctx =>
            {
                var sub = ctx.Principal?.FindFirst(AppClaims.Subject)?.Value;
                var stamp = ctx.Principal?.FindFirst(AppClaims.SecurityStamp)?.Value;
                if (!int.TryParse(sub, out var userId)) { ctx.Fail("Invalid subject."); return; }
                var db = ctx.HttpContext.RequestServices.GetRequiredService<AppDbContext>();
                var user = await db.Users.AsNoTracking().Where(u => u.Id == userId)
                    .Select(u => new { u.SecurityStamp, u.IsActive, u.IsDeleted }).FirstOrDefaultAsync(ctx.HttpContext.RequestAborted);
                if (user == null || !user.IsActive || user.IsDeleted || user.SecurityStamp != stamp) ctx.Fail("Token revoked.");
            }
        };
    });

builder.Services.AddAuthorization(o =>
{
    // Secure by default: every endpoint requires a signed-in user unless marked [AllowAnonymous].
    o.FallbackPolicy = new AuthorizationPolicyBuilder().RequireAuthenticatedUser().Build();
});

// ------------------------------------------------------------------ rate limiting
var authLimit = config.GetValue("RateLimiting:AuthPermitPerMinute", 10);
var uploadLimit = config.GetValue("RateLimiting:UploadPermitPerMinute", 10);
var globalLimit = config.GetValue("RateLimiting:GlobalPermitPerMinute", 300);
static string ClientKey(HttpContext c) => c.Connection.RemoteIpAddress?.ToString() ?? "unknown";
builder.Services.AddRateLimiter(o =>
{
    o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    o.OnRejected = async (ctx, ct) =>
    {
        ctx.HttpContext.Response.ContentType = "application/problem+json";
        await ctx.HttpContext.Response.WriteAsJsonAsync(new ProblemDetails
        {
            Status = 429, Title = "Too many requests. Please wait a moment and try again.", Extensions = { ["code"] = "rate_limited" }
        }, ct);
    };
    o.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(c => RateLimitPartition.GetFixedWindowLimiter(ClientKey(c),
        _ => new FixedWindowRateLimiterOptions { PermitLimit = globalLimit, Window = TimeSpan.FromMinutes(1) }));
    o.AddPolicy("auth", c => RateLimitPartition.GetFixedWindowLimiter(ClientKey(c),
        _ => new FixedWindowRateLimiterOptions { PermitLimit = authLimit, Window = TimeSpan.FromMinutes(1) }));
    o.AddPolicy("upload", c => RateLimitPartition.GetFixedWindowLimiter(ClientKey(c),
        _ => new FixedWindowRateLimiterOptions { PermitLimit = uploadLimit, Window = TimeSpan.FromMinutes(1) }));
});

// ------------------------------------------------------------------ CORS
var allowedOrigins = config.GetSection("Cors:AllowedOrigins").Get<string[]>() ?? [];
builder.Services.AddCors(o => o.AddDefaultPolicy(p =>
{
    p.SetIsOriginAllowed(origin =>
        {
            if (allowedOrigins.Contains(origin, StringComparer.OrdinalIgnoreCase)) return true;
            // Flutter web dev server uses a random localhost port.
            return env.IsDevelopment() && Uri.TryCreate(origin, UriKind.Absolute, out var u)
                                       && (u.Host == "localhost" || u.Host == "127.0.0.1");
        })
        .AllowAnyHeader().AllowAnyMethod().WithExposedHeaders("Content-Disposition");
}));

// ------------------------------------------------------------------ MVC, errors, swagger
builder.Services.AddControllers().AddJsonOptions(o =>
{
    o.JsonSerializerOptions.Converters.Add(new JsonStringEnumConverter());
    o.JsonSerializerOptions.DefaultIgnoreCondition = JsonIgnoreCondition.Never;
});
builder.Services.AddProblemDetails();
builder.Services.AddExceptionHandler<GlobalExceptionHandler>();
builder.Services.AddHttpContextAccessor();
builder.Services.AddHealthChecks().AddCheck<DatabaseHealthCheck>("database");
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen(o =>
{
    o.SwaggerDoc("v1", new OpenApiInfo { Title = "HR Hiring Management System API", Version = "v1" });
    var xml = Path.Combine(AppContext.BaseDirectory, "HRHiringSystemAPI.xml");
    if (File.Exists(xml)) o.IncludeXmlComments(xml);
    o.AddSecurityDefinition("Bearer", new OpenApiSecurityScheme
    {
        Type = SecuritySchemeType.Http, Scheme = "bearer", BearerFormat = "JWT", In = ParameterLocation.Header,
        Description = "Paste the access token returned by /api/auth/login."
    });
    o.AddSecurityRequirement(new OpenApiSecurityRequirement
    {
        { new OpenApiSecurityScheme { Reference = new OpenApiReference { Type = ReferenceType.SecurityScheme, Id = "Bearer" } }, [] }
    });
});

// ------------------------------------------------------------------ application services
builder.Services.AddScoped<ICurrentUser, CurrentUser>();
builder.Services.AddScoped(typeof(IGeneric<>), typeof(Generic<>));
builder.Services.AddScoped<IAuditService, AuditService>();
builder.Services.AddScoped<INotificationService, NotificationService>();
builder.Services.AddSingleton<IEmailSender, SmtpEmailSender>();
builder.Services.AddSingleton<IFileStorage, LocalFileStorage>();
builder.Services.AddSingleton<IScreeningEngine, RuleBasedScreeningEngine>();
builder.Services.AddScoped<TokenService>();
builder.Services.AddScoped<AuthService>();
builder.Services.AddScoped<AdminService>();
builder.Services.AddScoped<DepartmentService>();
builder.Services.AddScoped<HiringRequestService>();
builder.Services.AddScoped<JobService>();
builder.Services.AddScoped<CandidateService>();
builder.Services.AddScoped<ScreeningService>();
builder.Services.AddScoped<ApplicationService>();
builder.Services.AddScoped<InterviewService>();
builder.Services.AddScoped<TrainingService>();
builder.Services.AddScoped<NotificationQueryService>();
builder.Services.AddScoped<DashboardService>();
builder.Services.AddScoped<ReportService>();
if (config.GetValue("Email:DispatcherEnabled", true)) builder.Services.AddHostedService<EmailDispatcher>();

var app = builder.Build();

if (ephemeralKey)
    app.Logger.LogWarning("Jwt:Key is not configured: using an EPHEMERAL signing key (Development only). Sessions end on restart.");

await DbInitializer.InitializeAsync(app.Services, config, app.Logger);

// ------------------------------------------------------------------ pipeline
// Behind the bundled web server / tunnel (tools/serve.js) every request arrives from 127.0.0.1.
// Trust X-Forwarded-For only from loopback (the framework default), so rate limits apply per visitor.
app.UseForwardedHeaders(new ForwardedHeadersOptions { ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto });
app.UseExceptionHandler();
app.UseStatusCodePages();
if (!app.Environment.IsDevelopment() && !app.Environment.IsEnvironment("Testing")) app.UseHsts();

app.Use(async (ctx, next) =>
{
    var h = ctx.Response.Headers;
    h["X-Content-Type-Options"] = "nosniff";
    h["X-Frame-Options"] = "DENY";
    h["Referrer-Policy"] = "no-referrer";
    h["Permissions-Policy"] = "camera=(), microphone=(), geolocation=()";
    if (!ctx.Request.Path.StartsWithSegments("/swagger")) h["Content-Security-Policy"] = "default-src 'none'; frame-ancestors 'none'";
    await next();
});

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}
if (config.GetValue("UseHttpsRedirection", false)) app.UseHttpsRedirection();

app.UseCors();
app.UseAuthentication();
app.UseRateLimiter();

// Accounts created with a temporary password may only change it (or sign out) until they do.
app.Use(async (ctx, next) =>
{
    if (ctx.User.HasClaim(c => c.Type == AppClaims.MustChangePassword))
    {
        var path = ctx.Request.Path.Value?.ToLowerInvariant() ?? "";
        var allowed = path is "/api/auth/change-password" or "/api/auth/me" or "/api/auth/logout" or "/api/auth/logout-all" or "/api/auth/refresh";
        if (!allowed && path.StartsWith("/api/"))
        {
            ctx.Response.StatusCode = StatusCodes.Status403Forbidden;
            await ctx.Response.WriteAsJsonAsync(new ProblemDetails
            {
                Status = 403, Title = "You must change your temporary password before continuing.",
                Extensions = { ["code"] = "password_change_required" }
            });
            return;
        }
    }
    await next();
});

app.UseAuthorization();

app.MapControllers();
app.MapHealthChecks("/health").AllowAnonymous();
app.MapGet("/", () => Results.Redirect(app.Environment.IsDevelopment() ? "/swagger" : "/health")).AllowAnonymous().ExcludeFromDescription();

app.Run();

/// <summary>Exposed for WebApplicationFactory integration tests.</summary>
public partial class Program;
