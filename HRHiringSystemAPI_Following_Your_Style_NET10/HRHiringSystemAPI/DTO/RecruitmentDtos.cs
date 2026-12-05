using System.ComponentModel.DataAnnotations;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;

namespace HRHiringSystemAPI.DTO;

public class SkillInput
{
    [Required, StringLength(100, MinimumLength = 1)] public string Name { get; set; } = "";
    public bool IsRequired { get; set; } = true;
}

public record SkillDto(string Name, bool IsRequired);

// ---------------------------------------------------------------- Hiring requests

public class HiringRequestUpsert
{
    [Required, StringLength(150, MinimumLength = 2)] public string Title { get; set; } = "";
    [Range(1, int.MaxValue)] public int DepartmentId { get; set; }
    [Range(1, 500)] public int Headcount { get; set; } = 1;
    public EmploymentType EmploymentType { get; set; }
    public WorkMode WorkMode { get; set; }
    [Required, StringLength(150, MinimumLength = 2)] public string Location { get; set; } = "";
    [Required, StringLength(4000, MinimumLength = 10)] public string Description { get; set; } = "";
    [MaxLength(4000)] public string? Responsibilities { get; set; }
    [MaxLength(4000)] public string? Qualifications { get; set; }
    [Range(0, 50)] public int MinExperienceYears { get; set; }
    public EducationLevel EducationLevel { get; set; }
    [Range(0, 100_000_000)] public decimal? SalaryMin { get; set; }
    [Range(0, 100_000_000)] public decimal? SalaryMax { get; set; }
    [StringLength(3, MinimumLength = 3)] public string? Currency { get; set; }
    public Priority Priority { get; set; } = Priority.Medium;
    [Required, StringLength(2000, MinimumLength = 5)] public string Reason { get; set; } = "";
    public DateTime? ExpectedHireDate { get; set; }
    public List<SkillInput> Skills { get; set; } = [];
}

public class HiringRequestQuery : PageQuery
{
    public HiringRequestStatus? Status { get; set; }
    public int? DepartmentId { get; set; }
    public Priority? Priority { get; set; }
    /// <summary>Only requests waiting at a stage the caller is permitted to review.</summary>
    public bool AwaitingMyReview { get; set; }
    public bool Mine { get; set; }
}

public class TrainingRequirementInput
{
    [Required, StringLength(200, MinimumLength = 2)] public string Title { get; set; } = "";
    public TrainingRequirementType Type { get; set; }
    [MaxLength(2000)] public string? Description { get; set; }
    [Range(1, 2000)] public int? DurationHours { get; set; }
    public bool IsMandatory { get; set; } = true;
}

public class ReviewRequest
{
    public ApprovalDecision Decision { get; set; }
    [MaxLength(2000)] public string? Comments { get; set; }
    /// <summary>Only used at the Training stage; replaces the request's training requirements.</summary>
    public List<TrainingRequirementInput>? TrainingRequirements { get; set; }
}

public record HiringRequestListItemDto(
    int Id, string Title, string DepartmentName, int Headcount, Priority Priority, HiringRequestStatus Status,
    string? CurrentStageCode, string? CurrentStageName, string CreatedByName, DateTime CreatedAt,
    DateTime? ExpectedHireDate, bool CanReview);

public record ApprovalDto(int Id, string StageCode, string StageName, string ReviewerName,
    ApprovalDecision Decision, string? Comments, DateTime CreatedAt);

public record TrainingRequirementDto(int Id, string Title, TrainingRequirementType Type, string? Description,
    int? DurationHours, bool IsMandatory);

public record HiringRequestDto(
    int Id, string Title, int DepartmentId, string DepartmentName, int Headcount, EmploymentType EmploymentType,
    WorkMode WorkMode, string Location, string Description, string? Responsibilities, string? Qualifications,
    int MinExperienceYears, EducationLevel EducationLevel, decimal? SalaryMin, decimal? SalaryMax, string? Currency,
    Priority Priority, string Reason, DateTime? ExpectedHireDate, HiringRequestStatus Status,
    string? CurrentStageCode, string? CurrentStageName, int CreatedById, string CreatedByName,
    DateTime CreatedAt, DateTime? UpdatedAt, DateTime? SubmittedAt, DateTime? DecidedAt,
    IReadOnlyList<SkillDto> Skills, IReadOnlyList<ApprovalDto> Approvals,
    IReadOnlyList<TrainingRequirementDto> TrainingRequirements, IReadOnlyList<JobSummaryDto> Jobs,
    IReadOnlyList<ApprovalStageDto> Stages, int RemainingHeadcount,
    bool CanEdit, bool CanSubmit, bool CanReview, bool CanCancel, bool CanCreateJob);

// ---------------------------------------------------------------- Jobs

public class JobUpsert
{
    /// <summary>Required on create: the approved hiring request this vacancy fulfils.</summary>
    public int HiringRequestId { get; set; }
    [Required, StringLength(150, MinimumLength = 2)] public string Title { get; set; } = "";
    [Range(1, int.MaxValue)] public int DepartmentId { get; set; }
    [Required, StringLength(4000, MinimumLength = 10)] public string Description { get; set; } = "";
    [MaxLength(4000)] public string? Responsibilities { get; set; }
    [MaxLength(4000)] public string? Qualifications { get; set; }
    [Range(0, 50)] public int MinExperienceYears { get; set; }
    public EducationLevel EducationLevel { get; set; }
    public EmploymentType EmploymentType { get; set; }
    public WorkMode WorkMode { get; set; }
    [Required, StringLength(150, MinimumLength = 2)] public string Location { get; set; } = "";
    [Range(0, 100_000_000)] public decimal? SalaryMin { get; set; }
    [Range(0, 100_000_000)] public decimal? SalaryMax { get; set; }
    [StringLength(3, MinimumLength = 3)] public string? Currency { get; set; }
    [Range(1, 500)] public int Openings { get; set; } = 1;
    public DateTime? ApplicationDeadline { get; set; }
    public List<SkillInput> Skills { get; set; } = [];
    public List<string> RequiredCertifications { get; set; } = [];
}

public class JobQuery : PageQuery
{
    public int? DepartmentId { get; set; }
    public EmploymentType? EmploymentType { get; set; }
    public WorkMode? WorkMode { get; set; }
    [MaxLength(100)] public string? Location { get; set; }
    /// <summary>HR management list only.</summary>
    public JobStatus? Status { get; set; }
    public int? HiringRequestId { get; set; }
}

public record JobSummaryDto(
    int Id, string Title, string DepartmentName, string Location, EmploymentType EmploymentType, WorkMode WorkMode,
    JobStatus Status, DateTime? ApplicationDeadline, DateTime? PublishedAt, int Openings, int ApplicationCount,
    bool IsAcceptingApplications, bool IsSaved, decimal? SalaryMin, decimal? SalaryMax, string? Currency,
    IReadOnlyList<string> Skills);

public record JobDto(
    int Id, string Title, int DepartmentId, string DepartmentName, string Description, string? Responsibilities,
    string? Qualifications, int MinExperienceYears, EducationLevel EducationLevel, EmploymentType EmploymentType,
    WorkMode WorkMode, string Location, decimal? SalaryMin, decimal? SalaryMax, string? Currency, int Openings,
    DateTime? ApplicationDeadline, JobStatus Status, DateTime? PublishedAt, DateTime? ClosedAt, DateTime CreatedAt,
    IReadOnlyList<SkillDto> Skills, IReadOnlyList<string> RequiredCertifications,
    bool IsAcceptingApplications, bool IsSaved, int? MyApplicationId,
    // HR-only fields (null for candidates / anonymous visitors)
    int? HiringRequestId, string? HiringRequestTitle, string? CreatedByName,
    IReadOnlyList<ApplicationStage>? PipelineStages, int? ApplicationCount, int? HiredCount);

public class PipelineConfigRequest
{
    [Required, MinLength(1)] public List<ApplicationStage> Stages { get; set; } = [];
}

public record PipelineCardDto(int ApplicationId, int CandidateId, string CandidateName, DateTime AppliedAt,
    DateTime StageChangedAt, decimal? ScreeningScore, int InterviewCount);

public record PipelineColumnDto(ApplicationStage Stage, int Count, IReadOnlyList<PipelineCardDto> Cards);

public record JobPipelineDto(int JobId, string JobTitle, IReadOnlyList<PipelineColumnDto> Columns);

// ---------------------------------------------------------------- Candidates & CVs

public class EducationItem
{
    [Required, StringLength(200, MinimumLength = 2)] public string Institution { get; set; } = "";
    [Required, StringLength(200, MinimumLength = 2)] public string Degree { get; set; } = "";
    [MaxLength(200)] public string? FieldOfStudy { get; set; }
    public EducationLevel Level { get; set; }
    [Range(1950, 2100)] public int? StartYear { get; set; }
    [Range(1950, 2100)] public int? EndYear { get; set; }
}

public class ExperienceItem
{
    [Required, StringLength(200, MinimumLength = 1)] public string Company { get; set; } = "";
    [Required, StringLength(200, MinimumLength = 1)] public string Title { get; set; } = "";
    public DateTime? StartDate { get; set; }
    public DateTime? EndDate { get; set; }
    public bool IsCurrent { get; set; }
    [MaxLength(2000)] public string? Description { get; set; }
}

public class CertificationItem
{
    [Required, StringLength(200, MinimumLength = 2)] public string Name { get; set; } = "";
    [MaxLength(200)] public string? Issuer { get; set; }
    [Range(1950, 2100)] public int? Year { get; set; }
}

public class LanguageItem
{
    [Required, StringLength(100, MinimumLength = 2)] public string Name { get; set; } = "";
    [MaxLength(50)] public string? Proficiency { get; set; }
}

public class UpdateProfileRequest
{
    [Required, StringLength(150, MinimumLength = 2)] public string FullName { get; set; } = "";
    [Phone, MaxLength(30)] public string? Phone { get; set; }
    [MaxLength(300)] public string? Address { get; set; }
    [MaxLength(100)] public string? City { get; set; }
    [MaxLength(100)] public string? Country { get; set; }
    [MaxLength(200)] public string? Headline { get; set; }
    [MaxLength(4000)] public string? Summary { get; set; }
    [Url, MaxLength(300)] public string? LinkedInUrl { get; set; }
    [Url, MaxLength(300)] public string? PortfolioUrl { get; set; }
    [MaxLength(60)] public List<string> Skills { get; set; } = [];
    [MaxLength(20)] public List<EducationItem> Educations { get; set; } = [];
    [MaxLength(30)] public List<ExperienceItem> Experiences { get; set; } = [];
    [MaxLength(30)] public List<CertificationItem> Certifications { get; set; } = [];
    [MaxLength(20)] public List<LanguageItem> Languages { get; set; } = [];
}

public record CvDocumentDto(int Id, string FileName, long SizeBytes, string ContentType, DateTime UploadedAt,
    bool IsCurrent, CvParseStatus ParseStatus, string? ParseError);

public record CandidateProfileDto(
    int UserId, string FullName, string Email, string? Phone, string? Address, string? City, string? Country,
    string? Headline, string? Summary, string? LinkedInUrl, string? PortfolioUrl,
    IReadOnlyList<string> Skills, IReadOnlyList<EducationItem> Educations, IReadOnlyList<ExperienceItem> Experiences,
    IReadOnlyList<CertificationItem> Certifications, IReadOnlyList<LanguageItem> Languages,
    CvDocumentDto? CurrentCv, int CompletionPercent, IReadOnlyList<string> MissingSections);

/// <summary>Structured data extracted from a CV (rule-based). HR may correct it.</summary>
public class CvParsedData
{
    public List<string> Skills { get; set; } = [];
    public EducationLevel? HighestEducation { get; set; }
    public List<string> EducationEntries { get; set; } = [];
    [Range(0, 60)] public double? YearsOfExperience { get; set; }
    public List<string> ExperienceEntries { get; set; } = [];
    public List<string> Certifications { get; set; } = [];
    public List<string> Languages { get; set; } = [];
    public List<string> Projects { get; set; } = [];
    public List<string> Emails { get; set; } = [];
    public List<string> Phones { get; set; } = [];
    public List<string> Links { get; set; } = [];
}

public record CvDetailsDto(CvDocumentDto Document, CvParsedData? Parsed, string? CorrectedByName,
    DateTime? CorrectedAt, string? TextPreview);

public class DeleteAccountRequest
{
    [Required, MaxLength(128)] public string Password { get; set; } = "";
}

// ---------------------------------------------------------------- Applications

public class ApplyRequest
{
    [Range(1, int.MaxValue)] public int JobId { get; set; }
    /// <summary>Optional; defaults to the candidate's current CV.</summary>
    public int? CvDocumentId { get; set; }
    [MaxLength(4000)] public string? CoverLetter { get; set; }
}

public class AttachCvRequest
{
    [Range(1, int.MaxValue)] public int CvDocumentId { get; set; }
}

public class MoveStageRequest
{
    public ApplicationStage ToStage { get; set; }
    [MaxLength(2000)] public string? InternalNote { get; set; }
    [MaxLength(1000)] public string? Reason { get; set; }
    /// <summary>Optional message shown to the candidate.</summary>
    [MaxLength(1000)] public string? CandidateMessage { get; set; }
}

public class ApplicationQuery : PageQuery
{
    public int? JobId { get; set; }
    public ApplicationStage? Stage { get; set; }
    public int? DepartmentId { get; set; }
}

public record ApplicationListItemDto(
    int Id, int JobId, string JobTitle, string DepartmentName, int CandidateId, string CandidateName,
    string CandidateEmail, ApplicationStage Stage, DateTime AppliedAt, DateTime StageChangedAt,
    decimal? ScreeningScore, bool HasCv);

public record HistoryDto(int Id, ApplicationStage? FromStage, ApplicationStage ToStage, string? ChangedByName,
    DateTime ChangedAt, string? InternalNote, string? Reason, string? CandidateMessage);

public record ScreeningCriterionDto(string Name, decimal Score, int Weight, string Explanation);

public record ScreeningDto(
    int Id, DateTime CreatedAt, string? RunByName, string EngineVersion, decimal OverallScore,
    decimal SkillsScore, decimal ExperienceScore, decimal EducationScore, decimal? CertificationScore,
    IReadOnlyList<string> MatchedSkills, IReadOnlyList<string> MissingSkills,
    IReadOnlyList<ScreeningCriterionDto> Criteria, bool Reviewed, string? ReviewedByName,
    DateTime? ReviewedAt, string? ReviewNote);

public class ScreeningReviewRequest
{
    [MaxLength(2000)] public string? Note { get; set; }
}

public class CreateOfferRequest
{
    [Range(0, 100_000_000)] public decimal? SalaryAmount { get; set; }
    [StringLength(3, MinimumLength = 3)] public string? Currency { get; set; }
    public DateTime? StartDate { get; set; }
    [MaxLength(2000)] public string? Message { get; set; }
}

public class OfferResponseRequest
{
    public bool Accept { get; set; }
    [MaxLength(1000)] public string? Note { get; set; }
}

public record OfferDto(int Id, decimal? SalaryAmount, string? Currency, DateTime? StartDate, string? Message,
    OfferStatus Status, DateTime CreatedAt, DateTime? RespondedAt, string? CandidateResponseNote);

public record ApplicationDetailDto(
    int Id, int JobId, string JobTitle, string DepartmentName, JobStatus JobStatus,
    CandidateProfileDto Candidate, ApplicationStage Stage, DateTime AppliedAt, DateTime StageChangedAt,
    string? CoverLetter, CvDocumentDto? Cv, ScreeningDto? LatestScreening, IReadOnlyList<HistoryDto> History,
    IReadOnlyList<InterviewDto> Interviews, OfferDto? Offer,
    IReadOnlyList<ApplicationStage> EnabledStages, IReadOnlyList<ApplicationStage> AllowedTransitions);

public record PublicTimelineDto(string Label, DateTime At, string? Message);

/// <summary>Candidate view of an application. Contains no internal HR notes or scores.</summary>
public record MyApplicationDto(
    int Id, int JobId, string JobTitle, string DepartmentName, string Location, string Status,
    int ProgressStep, bool IsClosed, bool CanWithdraw, bool CanAttachCv, DateTime AppliedAt, DateTime LastUpdatedAt,
    CvDocumentDto? Cv, OfferDto? Offer, IReadOnlyList<PublicTimelineDto> Timeline,
    IReadOnlyList<CandidateInterviewDto> Interviews);

// ---------------------------------------------------------------- Interviews

public class ScheduleInterviewRequest
{
    [Range(1, int.MaxValue)] public int ApplicationId { get; set; }
    public InterviewType Type { get; set; }
    [Range(1, 10)] public int Round { get; set; } = 1;
    public DateTime ScheduledStartUtc { get; set; }
    [Range(15, 480)] public int DurationMinutes { get; set; } = 60;
    [Required, MaxLength(64)] public string TimeZoneId { get; set; } = "UTC";
    public InterviewMode Mode { get; set; }
    [Url, MaxLength(500)] public string? MeetingLink { get; set; }
    [MaxLength(300)] public string? Location { get; set; }
    [MaxLength(2000)] public string? Instructions { get; set; }
    [MaxLength(2000)] public string? InternalNotes { get; set; }
    [Required, MinLength(1), MaxLength(10)] public List<int> InterviewerIds { get; set; } = [];
    /// <summary>Move the application to the matching interview stage when it is enabled and ahead.</summary>
    public bool MoveApplicationStage { get; set; } = true;
}

public class RescheduleInterviewRequest
{
    public DateTime ScheduledStartUtc { get; set; }
    [Range(15, 480)] public int DurationMinutes { get; set; } = 60;
    [MaxLength(64)] public string? TimeZoneId { get; set; }
    [Url, MaxLength(500)] public string? MeetingLink { get; set; }
    [MaxLength(300)] public string? Location { get; set; }
    [MaxLength(500)] public string? Reason { get; set; }
}

public class CancelInterviewRequest
{
    [Required, StringLength(500, MinimumLength = 3)] public string Reason { get; set; } = "";
}

public class EvaluationRequest
{
    [Range(1, 5)] public int TechnicalScore { get; set; }
    [Range(1, 5)] public int CommunicationScore { get; set; }
    [Range(1, 5)] public int ProblemSolvingScore { get; set; }
    [Range(1, 5)] public int ExperienceScore { get; set; }
    [Range(1, 5)] public int JobSuitabilityScore { get; set; }
    public Recommendation Recommendation { get; set; }
    [MaxLength(2000)] public string? Strengths { get; set; }
    [MaxLength(2000)] public string? Concerns { get; set; }
    [MaxLength(4000)] public string? Comments { get; set; }
}

public class InterviewQuery : PageQuery
{
    public bool? Upcoming { get; set; }
    public bool AssignedToMe { get; set; }
    public int? ApplicationId { get; set; }
    public InterviewStatus? Status { get; set; }
    public DateTime? From { get; set; }
    public DateTime? To { get; set; }
}

public record InterviewerDto(int Id, string FullName, bool HasSubmitted);

public record EvaluationDto(int Id, int InterviewerId, string InterviewerName, int TechnicalScore,
    int CommunicationScore, int ProblemSolvingScore, int ExperienceScore, int JobSuitabilityScore,
    decimal OverallScore, Recommendation Recommendation, string? Strengths, string? Concerns, string? Comments,
    DateTime SubmittedAt);

public record InterviewDto(
    int Id, int ApplicationId, int JobId, string JobTitle, int CandidateId, string CandidateName,
    InterviewType Type, int Round, DateTime ScheduledStartUtc, int DurationMinutes, string TimeZoneId,
    InterviewMode Mode, string? MeetingLink, string? Location, string? Instructions, string? InternalNotes,
    InterviewStatus Status, int RescheduleCount, string? CancelReason,
    IReadOnlyList<InterviewerDto> Interviewers, IReadOnlyList<EvaluationDto> Evaluations,
    bool CanEvaluate, decimal? AverageScore);

/// <summary>Candidate view: no internal notes, interviewers or evaluations.</summary>
public record CandidateInterviewDto(
    int Id, int ApplicationId, string JobTitle, InterviewType Type, int Round, DateTime ScheduledStartUtc,
    int DurationMinutes, string TimeZoneId, InterviewMode Mode, string? MeetingLink, string? Location,
    string? Instructions, InterviewStatus Status);

// ---------------------------------------------------------------- Training

public class TrainingProgramRequest
{
    [Required, StringLength(200, MinimumLength = 2)] public string Title { get; set; } = "";
    [MaxLength(2000)] public string? Description { get; set; }
    [MaxLength(200)] public string? Provider { get; set; }
    [Range(1, 5000)] public int? DurationHours { get; set; }
    public bool IsCertification { get; set; }
    public bool IsActive { get; set; } = true;
}

public record TrainingProgramDto(int Id, string Title, string? Description, string? Provider, int? DurationHours,
    bool IsCertification, bool IsActive);

public class TrainingPlanItemInput
{
    public int? TrainingProgramId { get; set; }
    [MaxLength(200)] public string? Title { get; set; }
}

public class TrainingPlanRequest
{
    [Required, StringLength(200, MinimumLength = 2)] public string Title { get; set; } = "";
    [MaxLength(2000)] public string? Description { get; set; }
    [MaxLength(2000)] public string? Objectives { get; set; }
    public int? HiringRequestId { get; set; }
    public int? ApplicationId { get; set; }
    [MaxLength(150)] public string? TraineeName { get; set; }
    [MaxLength(150)] public string? TrainerName { get; set; }
    public DateTime? StartDate { get; set; }
    public DateTime? EndDate { get; set; }
    [MaxLength(2000)] public string? Notes { get; set; }
    [MaxLength(50)] public List<TrainingPlanItemInput> Items { get; set; } = [];
}

public class TrainingPlanStatusRequest
{
    public TrainingPlanStatus Status { get; set; }
}

public class TrainingItemProgressRequest
{
    public bool IsCompleted { get; set; }
    [MaxLength(200)] public string? CertificateReference { get; set; }
}

public class TrainingPlanQuery : PageQuery
{
    public TrainingPlanStatus? Status { get; set; }
    public int? HiringRequestId { get; set; }
}

public record TrainingPlanItemDto(int Id, int? TrainingProgramId, string? ProgramTitle, string Title,
    bool IsCompleted, DateTime? CompletedAt, string? CertificateReference);

public record TrainingPlanDto(
    int Id, string Title, string? Description, string? Objectives, int? HiringRequestId, string? HiringRequestTitle,
    int? ApplicationId, string TraineeName, string? TrainerName, DateTime? StartDate, DateTime? EndDate,
    TrainingPlanStatus Status, string? Notes, int ProgressPercent, IReadOnlyList<TrainingPlanItemDto> Items,
    DateTime CreatedAt);
