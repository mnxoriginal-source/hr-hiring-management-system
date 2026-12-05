using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using HRHiringSystemAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace HRHiringSystemAPI.Controllers;

/// <summary>Administration: HR accounts, audit log, workflow and screening settings. Admin only.</summary>
[ApiController]
[Route("api/admin")]
[Authorize(Roles = Roles.Admin)]
public class AdminController(AdminService admin) : ControllerBase
{
    [HttpGet("hr-users")]
    public Task<PagedResult<HrUserDto>> ListHr([FromQuery] HrUserQuery q, CancellationToken ct) => admin.ListHrAsync(q, ct);

    [HttpGet("hr-users/{id:int}")]
    public Task<HrUserDto> GetHr(int id, CancellationToken ct) => admin.GetHrAsync(id, ct);

    [HttpPost("hr-users")]
    public async Task<ActionResult<HrUserDto>> CreateHr(CreateHrUserRequest req, CancellationToken ct)
    {
        var dto = await admin.CreateHrAsync(req, ct);
        return CreatedAtAction(nameof(GetHr), new { id = dto.Id }, dto);
    }

    [HttpPut("hr-users/{id:int}")]
    public Task<HrUserDto> UpdateHr(int id, UpdateHrUserRequest req, CancellationToken ct) => admin.UpdateHrAsync(id, req, ct);

    [HttpPost("hr-users/{id:int}/activate")]
    public Task<HrUserDto> Activate(int id, CancellationToken ct) => admin.SetActiveAsync(id, true, ct);

    /// <summary>Deactivation immediately invalidates the user's access and refresh tokens.</summary>
    [HttpPost("hr-users/{id:int}/deactivate")]
    public Task<HrUserDto> Deactivate(int id, CancellationToken ct) => admin.SetActiveAsync(id, false, ct);

    [HttpPost("hr-users/{id:int}/reset-password")]
    public async Task<ActionResult<MessageResponse>> ResetPassword(int id, AdminResetPasswordRequest req, CancellationToken ct)
    {
        await admin.ResetHrPasswordAsync(id, req.NewPassword, ct);
        return new MessageResponse("Password reset. The user must change it at next sign-in.");
    }

    [HttpDelete("hr-users/{id:int}")]
    public async Task<IActionResult> DeleteHr(int id, CancellationToken ct)
    {
        await admin.DeleteHrAsync(id, ct);
        return NoContent();
    }

    [HttpGet("audit-logs")]
    public Task<PagedResult<AuditLogDto>> AuditLogs([FromQuery] AuditLogQuery q, CancellationToken ct) => admin.AuditLogsAsync(q, ct);

    [HttpGet("approval-stages")]
    public Task<List<ApprovalStageDto>> Stages(CancellationToken ct) => admin.GetStagesAsync(ct);

    [HttpPut("approval-stages")]
    public Task<List<ApprovalStageDto>> UpdateStages(UpdateApprovalStagesRequest req, CancellationToken ct) => admin.UpdateStagesAsync(req, ct);

    [HttpGet("screening-weights")]
    public Task<ScreeningWeightsDto> Weights(CancellationToken ct) => admin.GetWeightsAsync(ct);

    [HttpPut("screening-weights")]
    public Task<ScreeningWeightsDto> UpdateWeights(UpdateScreeningWeightsRequest req, CancellationToken ct) => admin.UpdateWeightsAsync(req, ct);
}

[ApiController]
[Route("api/departments")]
public class DepartmentsController(DepartmentService departments) : ControllerBase
{
    /// <summary>Public: used by the job board filters and registration-free browsing.</summary>
    [HttpGet]
    [AllowAnonymous]
    public Task<List<DepartmentDto>> List([FromQuery] bool includeInactive, CancellationToken ct) =>
        departments.ListAsync(includeInactive && (User.IsInRole(Roles.Admin) || User.IsInRole(Roles.HR)), ct);

    [HttpPost]
    [Authorize(Roles = Roles.Admin)]
    public Task<DepartmentDto> Create(DepartmentRequest req, CancellationToken ct) => departments.CreateAsync(req, ct);

    [HttpPut("{id:int}")]
    [Authorize(Roles = Roles.Admin)]
    public Task<DepartmentDto> Update(int id, DepartmentRequest req, CancellationToken ct) => departments.UpdateAsync(id, req, ct);

    [HttpDelete("{id:int}")]
    [Authorize(Roles = Roles.Admin)]
    public async Task<IActionResult> Delete(int id, CancellationToken ct)
    {
        await departments.DeleteAsync(id, ct);
        return NoContent();
    }
}

[ApiController]
[Route("api/users")]
[Authorize(Roles = Roles.HrOrAdmin)]
public class UsersController(AdminService admin) : ControllerBase
{
    /// <summary>Active HR users, used to pick interviewers.</summary>
    [HttpGet("hr-directory")]
    public Task<List<LookupUserDto>> HrDirectory(CancellationToken ct) => admin.HrDirectoryAsync(ct);
}

[ApiController]
[Route("api/notifications")]
public class NotificationsController(NotificationQueryService notifications) : ControllerBase
{
    [HttpGet]
    public Task<PagedResult<NotificationDto>> Mine([FromQuery] PageQuery q, [FromQuery] bool unreadOnly, CancellationToken ct) =>
        notifications.MineAsync(q, unreadOnly, ct);

    [HttpGet("unread-count")]
    public Task<UnreadCountDto> UnreadCount(CancellationToken ct) => notifications.UnreadCountAsync(ct);

    [HttpPost("{id:int}/read")]
    public async Task<IActionResult> MarkRead(int id, CancellationToken ct)
    {
        await notifications.MarkReadAsync(id, ct);
        return NoContent();
    }

    [HttpPost("read-all")]
    public async Task<IActionResult> MarkAllRead(CancellationToken ct)
    {
        await notifications.MarkAllReadAsync(ct);
        return NoContent();
    }
}

[ApiController]
[Route("api/dashboard")]
public class DashboardController(DashboardService dashboards) : ControllerBase
{
    [HttpGet("admin")]
    [Authorize(Roles = Roles.Admin)]
    public Task<AdminDashboardDto> Admin(CancellationToken ct) => dashboards.AdminAsync(ct);

    [HttpGet("hr")]
    [Authorize(Roles = Roles.HrOrAdmin)]
    public Task<HrDashboardDto> Hr(CancellationToken ct) => dashboards.HrAsync(ct);

    [HttpGet("candidate")]
    [Authorize(Roles = Roles.Candidate)]
    public Task<CandidateDashboardDto> Candidate(CancellationToken ct) => dashboards.CandidateAsync(ct);
}

[ApiController]
[Route("api/reports")]
[Authorize(Roles = Roles.HrOrAdmin)]
public class ReportsController(ReportService reports) : ControllerBase
{
    [HttpGet]
    public Task<ReportDto> Get([FromQuery] ReportQuery q, CancellationToken ct) => reports.BuildAsync(q, ct);

    /// <summary>Download the same report as .xlsx or .pdf.</summary>
    [HttpGet("export")]
    public async Task<IActionResult> Export([FromQuery] ReportQuery q, [FromQuery] ExportFormat format, CancellationToken ct)
    {
        var report = await reports.BuildAsync(q, ct);
        var stamp = DateTime.UtcNow.ToString("yyyyMMdd-HHmm");
        return format == ExportFormat.Pdf
            ? File(ReportService.ToPdf(report), "application/pdf", $"{q.Type}-report-{stamp}.pdf")
            : File(ReportService.ToExcel(report), "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", $"{q.Type}-report-{stamp}.xlsx");
    }
}
