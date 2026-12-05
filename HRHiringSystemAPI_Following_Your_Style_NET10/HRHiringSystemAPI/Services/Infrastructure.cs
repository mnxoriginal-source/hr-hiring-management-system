using HRHiringSystemAPI.Data;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using MailKit.Net.Smtp;
using MailKit.Security;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using MimeKit;

namespace HRHiringSystemAPI.Services;

// ---------------------------------------------------------------- Options (bound from configuration)

public class JwtOptions
{
    public string Key { get; set; } = "";
    public string Issuer { get; set; } = "HRHiringSystemAPI";
    public string Audience { get; set; } = "HRHiringSystemClient";
    public int AccessTokenMinutes { get; set; } = 15;
    public int RefreshTokenDays { get; set; } = 7;
}

public class StorageOptions
{
    /// <summary>Folder for private files. Relative paths are resolved against the content root. Never served statically.</summary>
    public string Root { get; set; } = "App_Data/uploads";
    public long MaxCvBytes { get; set; } = 5 * 1024 * 1024;
}

public class EmailOptions
{
    public string? Host { get; set; }
    public int Port { get; set; } = 587;
    public bool UseStartTls { get; set; } = true;
    public string? Username { get; set; }
    public string? Password { get; set; }
    public string FromAddress { get; set; } = "no-reply@hrhiring.local";
    public string FromName { get; set; } = "HR Hiring Management System";
    public bool DispatcherEnabled { get; set; } = true;
    public int DispatchIntervalSeconds { get; set; } = 10;

    public bool IsConfigured => !string.IsNullOrWhiteSpace(Host);
}

public class FrontendOptions
{
    public string BaseUrl { get; set; } = "http://localhost:5173";
}

// ---------------------------------------------------------------- Audit

public interface IAuditService
{
    /// <summary>Adds an audit record to the current unit of work (saved with the caller's SaveChanges).</summary>
    void Log(string action, string? entityType = null, object? entityId = null, string? details = null,
        int? userId = null, string? userEmail = null);
}

public class AuditService(AppDbContext db, ICurrentUser user) : IAuditService
{
    public void Log(string action, string? entityType = null, object? entityId = null, string? details = null,
        int? userId = null, string? userEmail = null)
    {
        db.AuditLogs.Add(new AuditLog
        {
            UserId = userId ?? user.IdOrNull,
            UserEmail = userEmail ?? user.Email,
            Action = action,
            EntityType = entityType,
            EntityId = entityId?.ToString(),
            Details = details is { Length: > 2000 } ? details[..2000] : details,
            IpAddress = user.IpAddress
        });
    }
}

// ---------------------------------------------------------------- Notifications & email

/// <summary>
/// Creates in-app notifications and queues emails. Business services only describe *what*
/// happened; delivery is handled separately by <see cref="EmailDispatcher"/>.
/// Records are added to the caller's unit of work, so they commit atomically with the business change.
/// </summary>
public interface INotificationService
{
    Task NotifyAsync(int recipientId, NotificationType type, string title, string message,
        string? link = null, bool sendEmail = true, CancellationToken ct = default);

    Task NotifyManyAsync(IEnumerable<int> recipientIds, NotificationType type, string title, string message,
        string? link = null, bool sendEmail = true, CancellationToken ct = default);

    void QueueEmail(string toEmail, string subject, string body);
}

public class NotificationService(AppDbContext db) : INotificationService
{
    public async Task NotifyAsync(int recipientId, NotificationType type, string title, string message,
        string? link = null, bool sendEmail = true, CancellationToken ct = default)
        => await NotifyManyAsync([recipientId], type, title, message, link, sendEmail, ct);

    public async Task NotifyManyAsync(IEnumerable<int> recipientIds, NotificationType type, string title,
        string message, string? link = null, bool sendEmail = true, CancellationToken ct = default)
    {
        var ids = recipientIds.Distinct().ToList();
        if (ids.Count == 0) return;

        var recipients = await db.Users.AsNoTracking()
            .Where(u => ids.Contains(u.Id) && u.IsActive && !u.IsDeleted)
            .Select(u => new { u.Id, u.Email, u.FullName })
            .ToListAsync(ct);

        foreach (var r in recipients)
        {
            db.Notifications.Add(new Notification
            {
                RecipientId = r.Id, Type = type, Title = Trim(title, 200), Message = Trim(message, 1000), Link = link
            });
            if (sendEmail && !string.IsNullOrEmpty(r.Email))
                QueueEmail(r.Email, title, $"Hello {r.FullName},\n\n{message}\n\n— HR Hiring Management System");
        }
    }

    public void QueueEmail(string toEmail, string subject, string body) =>
        db.EmailLogs.Add(new EmailLog { ToEmail = toEmail, Subject = Trim(subject, 300), Body = Trim(body, 4000) });

    private static string Trim(string s, int max) => s.Length > max ? s[..max] : s;
}

public interface IEmailSender
{
    bool IsConfigured { get; }
    Task SendAsync(string to, string subject, string body, CancellationToken ct);
}

public class SmtpEmailSender(IOptions<EmailOptions> options) : IEmailSender
{
    private readonly EmailOptions _o = options.Value;
    public bool IsConfigured => _o.IsConfigured;

    public async Task SendAsync(string to, string subject, string body, CancellationToken ct)
    {
        var message = new MimeMessage();
        message.From.Add(new MailboxAddress(_o.FromName, _o.FromAddress));
        message.To.Add(MailboxAddress.Parse(to));
        message.Subject = subject;
        message.Body = new TextPart("plain") { Text = body };

        using var client = new SmtpClient();
        await client.ConnectAsync(_o.Host!, _o.Port, _o.UseStartTls ? SecureSocketOptions.StartTls : SecureSocketOptions.Auto, ct);
        if (!string.IsNullOrEmpty(_o.Username))
            await client.AuthenticateAsync(_o.Username, _o.Password ?? "", ct);
        await client.SendAsync(new MailKit.SendRequest(message), ct);
        await client.DisconnectAsync(true, ct);
    }
}

/// <summary>
/// Background worker that delivers queued emails. Without SMTP configuration emails are marked
/// <see cref="EmailStatus.NotConfigured"/> — they are never reported as sent.
/// </summary>
public class EmailDispatcher(IServiceScopeFactory scopes, IOptions<EmailOptions> options, ILogger<EmailDispatcher> logger)
    : BackgroundService
{
    private const int MaxAttempts = 3;

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!options.Value.DispatcherEnabled) return;
        var interval = TimeSpan.FromSeconds(Math.Max(2, options.Value.DispatchIntervalSeconds));
        while (!stoppingToken.IsCancellationRequested)
        {
            try { await DispatchBatchAsync(stoppingToken); }
            catch (Exception ex) when (ex is not OperationCanceledException)
            {
                logger.LogError(ex, "Email dispatch batch failed");
            }
            try { await Task.Delay(interval, stoppingToken); } catch (OperationCanceledException) { break; }
        }
    }

    public async Task DispatchBatchAsync(CancellationToken ct)
    {
        using var scope = scopes.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var sender = scope.ServiceProvider.GetRequiredService<IEmailSender>();

        var batch = await db.EmailLogs.Where(e => e.Status == EmailStatus.Pending)
            .OrderBy(e => e.Id).Take(20).ToListAsync(ct);
        if (batch.Count == 0) return;

        foreach (var email in batch)
        {
            email.ProcessedAt = DateTime.UtcNow;
            if (!sender.IsConfigured)
            {
                email.Status = EmailStatus.NotConfigured;
                email.Error = "No SMTP provider configured (Email:Host). Email was not sent.";
                continue;
            }
            try
            {
                email.Attempts++;
                await sender.SendAsync(email.ToEmail, email.Subject, email.Body, ct);
                email.Status = EmailStatus.AcceptedByProvider;
                email.Error = null;
            }
            catch (Exception ex) when (ex is not OperationCanceledException)
            {
                email.Error = ex.Message.Length > 1000 ? ex.Message[..1000] : ex.Message;
                if (email.Attempts >= MaxAttempts) email.Status = EmailStatus.Failed;
                logger.LogWarning("Email {Id} attempt {Attempt} failed: {Error}", email.Id, email.Attempts, ex.Message);
            }
        }
        await db.SaveChangesAsync(ct);
    }
}
