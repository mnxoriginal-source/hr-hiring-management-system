using System.ComponentModel.DataAnnotations;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using HRHiringSystemAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace HRHiringSystemAPI.Controllers;

/// <summary>Hiring requests and the OD → Training → Final approval workflow.</summary>
[ApiController]
[Route("api/hiring-requests")]
[Authorize(Roles = Roles.HrOrAdmin)]
public class HiringRequestsController(HiringRequestService service) : ControllerBase
{
    [HttpGet]
    public Task<PagedResult<HiringRequestListItemDto>> List([FromQuery] HiringRequestQuery q, CancellationToken ct) => service.ListAsync(q, ct);

    [HttpGet("{id:int}")]
    public Task<HiringRequestDto> Get(int id, CancellationToken ct) => service.GetAsync(id, ct);

    [HttpPost]
    [Authorize(Roles = Roles.HR)]
    public async Task<ActionResult<HiringRequestDto>> Create(HiringRequestUpsert req, CancellationToken ct)
    {
        var dto = await service.CreateAsync(req, ct);
        return CreatedAtAction(nameof(Get), new { id = dto.Id }, dto);
    }

    [HttpPut("{id:int}")]
    [Authorize(Roles = Roles.HR)]
    public Task<HiringRequestDto> Update(int id, HiringRequestUpsert req, CancellationToken ct) => service.UpdateAsync(id, req, ct);

    [HttpPost("{id:int}/submit")]
    [Authorize(Roles = Roles.HR)]
    public Task<HiringRequestDto> Submit(int id, CancellationToken ct) => service.SubmitAsync(id, ct);

    /// <summary>Approve / reject / request changes at the current stage. Requires that stage's permission.</summary>
    [HttpPost("{id:int}/review")]
    public Task<HiringRequestDto> Review(int id, ReviewRequest req, CancellationToken ct) => service.ReviewAsync(id, req, ct);

    [HttpPost("{id:int}/cancel")]
    public Task<HiringRequestDto> Cancel(int id, CancellationToken ct) => service.CancelAsync(id, ct);
}

[ApiController]
[Route("api/jobs")]
public class JobsController(JobService jobs) : ControllerBase
{
    /// <summary>Public job board (published, open vacancies only).</summary>
    [HttpGet]
    [AllowAnonymous]
    public Task<PagedResult<JobSummaryDto>> Public([FromQuery] JobQuery q, CancellationToken ct) => jobs.PublicListAsync(q, ct);

    /// <summary>Vacancy details. Anonymous and candidates see published vacancies only, without internal fields.</summary>
    [HttpGet("{id:int}")]
    [AllowAnonymous]
    public Task<JobDto> Get(int id, CancellationToken ct) => jobs.GetAsync(id, ct);

    [HttpGet("manage")]
    [Authorize(Roles = Roles.HrOrAdmin)]
    public Task<PagedResult<JobSummaryDto>> Manage([FromQuery] JobQuery q, CancellationToken ct) => jobs.ManageListAsync(q, ct);

    [HttpPost]
    [Authorize(Roles = Roles.HR)]
    public async Task<ActionResult<JobDto>> Create(JobUpsert req, CancellationToken ct)
    {
        var dto = await jobs.CreateAsync(req, ct);
        return CreatedAtAction(nameof(Get), new { id = dto.Id }, dto);
    }

    [HttpPut("{id:int}")]
    [Authorize(Roles = Roles.HR)]
    public Task<JobDto> Update(int id, JobUpsert req, CancellationToken ct) => jobs.UpdateAsync(id, req, ct);

    [HttpPost("{id:int}/publish")]
    [Authorize(Roles = Roles.HR)]
    public Task<JobDto> Publish(int id, CancellationToken ct) => jobs.PublishAsync(id, ct);

    [HttpPost("{id:int}/unpublish")]
    [Authorize(Roles = Roles.HR)]
    public Task<JobDto> Unpublish(int id, CancellationToken ct) => jobs.UnpublishAsync(id, ct);

    [HttpPost("{id:int}/close")]
    [Authorize(Roles = Roles.HR)]
    public Task<JobDto> Close(int id, CancellationToken ct) => jobs.CloseAsync(id, ct);

    [HttpPost("{id:int}/archive")]
    [Authorize(Roles = Roles.HrOrAdmin)]
    public Task<JobDto> Archive(int id, CancellationToken ct) => jobs.ArchiveAsync(id, ct);

    [HttpPut("{id:int}/pipeline")]
    [Authorize(Roles = Roles.HR)]
    public Task<JobDto> ConfigurePipeline(int id, PipelineConfigRequest req, CancellationToken ct) => jobs.UpdatePipelineAsync(id, req, ct);

    /// <summary>Kanban view of the vacancy's applicants.</summary>
    [HttpGet("{id:int}/pipeline")]
    [Authorize(Roles = Roles.HrOrAdmin)]
    public Task<JobPipelineDto> Pipeline(int id, CancellationToken ct) => jobs.PipelineAsync(id, ct);

    [HttpGet("saved")]
    [Authorize(Roles = Roles.Candidate)]
    public Task<PagedResult<JobSummaryDto>> Saved([FromQuery] PageQuery q, CancellationToken ct) => jobs.SavedJobsAsync(q, ct);

    [HttpPost("{id:int}/save")]
    [Authorize(Roles = Roles.Candidate)]
    public async Task<IActionResult> Save(int id, CancellationToken ct)
    {
        await jobs.SaveAsync(id, true, ct);
        return NoContent();
    }

    [HttpDelete("{id:int}/save")]
    [Authorize(Roles = Roles.Candidate)]
    public async Task<IActionResult> Unsave(int id, CancellationToken ct)
    {
        await jobs.SaveAsync(id, false, ct);
        return NoContent();
    }
}

/// <summary>Candidate self-service: profile, CVs, account deletion.</summary>
[ApiController]
[Route("api/candidates")]
public class CandidatesController(CandidateService candidates, ICurrentUser current) : ControllerBase
{
    [HttpGet("me")]
    [Authorize(Roles = Roles.Candidate)]
    public Task<CandidateProfileDto> Me(CancellationToken ct) => candidates.GetProfileAsync(current.Id, ct);

    [HttpPut("me")]
    [Authorize(Roles = Roles.Candidate)]
    public Task<CandidateProfileDto> UpdateMe(UpdateProfileRequest req, CancellationToken ct) => candidates.UpdateProfileAsync(req, ct);

    [HttpGet("me/cvs")]
    [Authorize(Roles = Roles.Candidate)]
    public Task<List<CvDocumentDto>> MyCvs(CancellationToken ct) => candidates.MyCvsAsync(ct);

    /// <summary>Upload a CV (PDF or DOCX, max 5 MB). The file is validated by content, not only by extension.</summary>
    [HttpPost("me/cvs")]
    [Authorize(Roles = Roles.Candidate)]
    [EnableRateLimiting("upload")]
    [RequestSizeLimit(6 * 1024 * 1024)]
    [Consumes("multipart/form-data")]
    public Task<CvDocumentDto> Upload(IFormFile? file, CancellationToken ct) => candidates.UploadCvAsync(file, ct);

    [HttpPost("me/cvs/{id:int}/current")]
    [Authorize(Roles = Roles.Candidate)]
    public async Task<IActionResult> SetCurrent(int id, CancellationToken ct)
    {
        await candidates.SetCurrentCvAsync(id, ct);
        return NoContent();
    }

    [HttpDelete("me/cvs/{id:int}")]
    [Authorize(Roles = Roles.Candidate)]
    public async Task<IActionResult> DeleteCv(int id, CancellationToken ct)
    {
        await candidates.DeleteCvAsync(id, ct);
        return NoContent();
    }

    /// <summary>Delete (anonymize) the signed-in candidate account. Requires the password.</summary>
    [HttpPost("me/delete")]
    [Authorize(Roles = Roles.Candidate)]
    [EnableRateLimiting("auth")]
    public async Task<IActionResult> DeleteMe(DeleteAccountRequest req, CancellationToken ct)
    {
        await candidates.DeleteMyAccountAsync(req.Password, ct);
        return NoContent();
    }

    /// <summary>Staff view of a candidate who applied to at least one vacancy.</summary>
    [HttpGet("{id:int}")]
    [Authorize(Roles = Roles.HrOrAdmin)]
    public Task<CandidateProfileDto> Get(int id, CancellationToken ct) => candidates.GetForStaffAsync(id, ct);
}

[ApiController]
[Route("api/cvs")]
public class CvsController(CandidateService candidates) : ControllerBase
{
    /// <summary>Download a CV. Owner, HR or Admin only. Downloads by staff are audited.</summary>
    [HttpGet("{id:int}/download")]
    public async Task<IActionResult> Download(int id, CancellationToken ct)
    {
        var (stream, contentType, name) = await candidates.OpenCvAsync(id, ct);
        return File(stream, contentType, name);
    }

    /// <summary>Extracted text and parsed fields (owner, HR or Admin).</summary>
    [HttpGet("{id:int}")]
    public Task<CvDetailsDto> Details(int id, CancellationToken ct) => candidates.CvDetailsAsync(id, ct);

    /// <summary>HR correction of parsed CV data.</summary>
    [HttpPut("{id:int}/parsed")]
    [Authorize(Roles = Roles.HrOrAdmin)]
    public Task<CvDetailsDto> Correct(int id, CvParsedData data, CancellationToken ct) => candidates.CorrectParsedDataAsync(id, data, ct);
}

public class WithdrawRequest
{
    [MaxLength(1000)] public string? Reason { get; set; }
}

[ApiController]
[Route("api/applications")]
public class ApplicationsController(ApplicationService applications, ScreeningService screening) : ControllerBase
{
    // ---- candidate
    [HttpPost]
    [Authorize(Roles = Roles.Candidate)]
    public Task<MyApplicationDto> Apply(ApplyRequest req, CancellationToken ct) => applications.ApplyAsync(req, ct);

    [HttpGet("mine")]
    [Authorize(Roles = Roles.Candidate)]
    public Task<PagedResult<MyApplicationDto>> Mine([FromQuery] PageQuery q, CancellationToken ct) => applications.MineAsync(q, ct);

    [HttpGet("mine/{id:int}")]
    [Authorize(Roles = Roles.Candidate)]
    public Task<MyApplicationDto> GetMine(int id, CancellationToken ct) => applications.GetMineAsync(id, ct);

    [HttpPost("mine/{id:int}/cv")]
    [Authorize(Roles = Roles.Candidate)]
    public Task<MyApplicationDto> AttachCv(int id, AttachCvRequest req, CancellationToken ct) => applications.AttachCvAsync(id, req.CvDocumentId, ct);

    [HttpPost("mine/{id:int}/withdraw")]
    [Authorize(Roles = Roles.Candidate)]
    public Task<MyApplicationDto> Withdraw(int id, WithdrawRequest req, CancellationToken ct) => applications.WithdrawAsync(id, req.Reason, ct);

    [HttpPost("mine/{id:int}/offer-response")]
    [Authorize(Roles = Roles.Candidate)]
    public Task<MyApplicationDto> RespondToOffer(int id, OfferResponseRequest req, CancellationToken ct) => applications.RespondToOfferAsync(id, req, ct);

    // ---- HR
    [HttpGet]
    [Authorize(Roles = Roles.HrOrAdmin)]
    public Task<PagedResult<ApplicationListItemDto>> List([FromQuery] ApplicationQuery q, CancellationToken ct) => applications.ListAsync(q, ct);

    [HttpGet("{id:int}")]
    [Authorize(Roles = Roles.HrOrAdmin)]
    public Task<ApplicationDetailDto> Get(int id, CancellationToken ct) => applications.GetDetailAsync(id, ct);

    [HttpPost("{id:int}/stage")]
    [Authorize(Roles = Roles.HR)]
    public Task<ApplicationDetailDto> MoveStage(int id, MoveStageRequest req, CancellationToken ct) => applications.MoveStageAsync(id, req, ct);

    [HttpPost("{id:int}/offer")]
    [Authorize(Roles = Roles.HR)]
    public Task<ApplicationDetailDto> SendOffer(int id, CreateOfferRequest req, CancellationToken ct) => applications.SendOfferAsync(id, req, ct);

    /// <summary>Re-run the explainable screening. Advisory only: it never changes the stage or rejects anyone.</summary>
    [HttpPost("{id:int}/screening")]
    [Authorize(Roles = Roles.HR)]
    public async Task<ActionResult<ScreeningDto>> RunScreening(int id, CancellationToken ct)
    {
        var result = await screening.RunAsync(id, false, ct);
        return result == null
            ? Conflict(new ProblemDetails { Title = "Screening needs a parsed CV attached to the application.", Status = 409 })
            : result;
    }

    [HttpGet("{id:int}/screening")]
    [Authorize(Roles = Roles.HrOrAdmin)]
    public Task<List<ScreeningDto>> ScreeningHistory(int id, CancellationToken ct) => screening.HistoryAsync(id, ct);

    [HttpPost("screening/{screeningId:int}/review")]
    [Authorize(Roles = Roles.HR)]
    public Task<ScreeningDto> ReviewScreening(int screeningId, ScreeningReviewRequest req, CancellationToken ct) =>
        screening.ReviewAsync(screeningId, req.Note, ct);
}

[ApiController]
[Route("api/interviews")]
public class InterviewsController(InterviewService interviews) : ControllerBase
{
    [HttpGet]
    [Authorize(Roles = Roles.HrOrAdmin)]
    public Task<PagedResult<InterviewDto>> List([FromQuery] InterviewQuery q, CancellationToken ct) => interviews.ListAsync(q, ct);

    [HttpGet("{id:int}")]
    [Authorize(Roles = Roles.HrOrAdmin)]
    public Task<InterviewDto> Get(int id, CancellationToken ct) => interviews.GetAsync(id, ct);

    [HttpGet("mine")]
    [Authorize(Roles = Roles.Candidate)]
    public Task<List<CandidateInterviewDto>> Mine(CancellationToken ct) => interviews.MineAsync(ct);

    [HttpPost]
    [Authorize(Roles = Roles.HR)]
    public Task<InterviewDto> Schedule(ScheduleInterviewRequest req, CancellationToken ct) => interviews.ScheduleAsync(req, ct);

    [HttpPut("{id:int}")]
    [Authorize(Roles = Roles.HR)]
    public Task<InterviewDto> Reschedule(int id, RescheduleInterviewRequest req, CancellationToken ct) => interviews.RescheduleAsync(id, req, ct);

    [HttpPost("{id:int}/cancel")]
    [Authorize(Roles = Roles.HR)]
    public Task<InterviewDto> Cancel(int id, CancelInterviewRequest req, CancellationToken ct) => interviews.CancelAsync(id, req.Reason, ct);

    [HttpPost("{id:int}/complete")]
    [Authorize(Roles = Roles.HR)]
    public Task<InterviewDto> Complete(int id, CancellationToken ct) => interviews.CompleteAsync(id, ct);

    /// <summary>Submit or update the caller's scorecard. Only assigned interviewers may evaluate.</summary>
    [HttpPost("{id:int}/evaluation")]
    [Authorize(Roles = Roles.HR)]
    public Task<InterviewDto> Evaluate(int id, EvaluationRequest req, CancellationToken ct) => interviews.EvaluateAsync(id, req, ct);
}

[ApiController]
[Route("api/training")]
public class TrainingController(TrainingService training) : ControllerBase
{
    [HttpGet("programs")]
    [Authorize(Roles = Roles.HrOrAdmin)]
    public Task<List<TrainingProgramDto>> Programs([FromQuery] bool includeInactive, CancellationToken ct) => training.ListProgramsAsync(includeInactive, ct);

    [HttpPost("programs")]
    [Authorize(Roles = Roles.HR)]
    public Task<TrainingProgramDto> CreateProgram(TrainingProgramRequest req, CancellationToken ct) => training.SaveProgramAsync(null, req, ct);

    [HttpPut("programs/{id:int}")]
    [Authorize(Roles = Roles.HR)]
    public Task<TrainingProgramDto> UpdateProgram(int id, TrainingProgramRequest req, CancellationToken ct) => training.SaveProgramAsync(id, req, ct);

    [HttpGet("plans")]
    [Authorize(Roles = Roles.HrOrAdmin)]
    public Task<PagedResult<TrainingPlanDto>> Plans([FromQuery] TrainingPlanQuery q, CancellationToken ct) => training.ListPlansAsync(q, ct);

    [HttpGet("plans/{id:int}")]
    [Authorize(Roles = Roles.HrOrAdmin)]
    public Task<TrainingPlanDto> Plan(int id, CancellationToken ct) => training.GetPlanAsync(id, ct);

    [HttpPost("plans")]
    [Authorize(Roles = Roles.HR)]
    public Task<TrainingPlanDto> CreatePlan(TrainingPlanRequest req, CancellationToken ct) => training.SavePlanAsync(null, req, ct);

    [HttpPut("plans/{id:int}")]
    [Authorize(Roles = Roles.HR)]
    public Task<TrainingPlanDto> UpdatePlan(int id, TrainingPlanRequest req, CancellationToken ct) => training.SavePlanAsync(id, req, ct);

    [HttpPost("plans/{id:int}/status")]
    [Authorize(Roles = Roles.HR)]
    public Task<TrainingPlanDto> SetStatus(int id, TrainingPlanStatusRequest req, CancellationToken ct) => training.SetStatusAsync(id, req.Status, ct);

    [HttpPost("plans/{id:int}/items/{itemId:int}")]
    [Authorize(Roles = Roles.HR)]
    public Task<TrainingPlanDto> ItemProgress(int id, int itemId, TrainingItemProgressRequest req, CancellationToken ct) =>
        training.SetItemProgressAsync(id, itemId, req, ct);

    [HttpGet("mine")]
    [Authorize(Roles = Roles.Candidate)]
    public Task<List<TrainingPlanDto>> Mine(CancellationToken ct) => training.MinePlansAsync(ct);
}
