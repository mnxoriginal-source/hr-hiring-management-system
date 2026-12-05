namespace HRHiringSystemAPI.Models;

// ---------------------------------------------------------------- Hiring requests

public class HiringRequest
{
    public int Id { get; set; }
    public string Title { get; set; } = "";
    public int DepartmentId { get; set; }
    public Department? Department { get; set; }
    public int Headcount { get; set; } = 1;
    public EmploymentType EmploymentType { get; set; }
    public WorkMode WorkMode { get; set; }
    public string Location { get; set; } = "";
    public string Description { get; set; } = "";
    public string? Responsibilities { get; set; }
    public string? Qualifications { get; set; }
    public int MinExperienceYears { get; set; }
    public EducationLevel EducationLevel { get; set; }
    public decimal? SalaryMin { get; set; }
    public decimal? SalaryMax { get; set; }
    public string? Currency { get; set; }
    public Priority Priority { get; set; } = Priority.Medium;
    public string Reason { get; set; } = "";
    public DateTime? ExpectedHireDate { get; set; }

    public HiringRequestStatus Status { get; set; } = HiringRequestStatus.Draft;
    public int? CurrentStageId { get; set; }
    public ApprovalStageDefinition? CurrentStage { get; set; }

    public int CreatedById { get; set; }
    public AppUser? CreatedBy { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? UpdatedAt { get; set; }
    public DateTime? SubmittedAt { get; set; }
    public DateTime? DecidedAt { get; set; }
    public byte[] RowVersion { get; set; } = [];

    public ICollection<HiringRequestSkill> Skills { get; set; } = new List<HiringRequestSkill>();
    public ICollection<HiringApproval> Approvals { get; set; } = new List<HiringApproval>();
    public ICollection<TrainingRequirement> TrainingRequirements { get; set; } = new List<TrainingRequirement>();
    public ICollection<Job> Jobs { get; set; } = new List<Job>();
}

public class HiringRequestSkill
{
    public int Id { get; set; }
    public int HiringRequestId { get; set; }
    public string Name { get; set; } = "";
    public bool IsRequired { get; set; } = true;
}

/// <summary>Immutable approval history record.</summary>
public class HiringApproval
{
    public int Id { get; set; }
    public int HiringRequestId { get; set; }
    public HiringRequest? HiringRequest { get; set; }
    public int StageId { get; set; }
    public ApprovalStageDefinition? Stage { get; set; }
    public int ReviewerId { get; set; }
    public AppUser? Reviewer { get; set; }
    public ApprovalDecision Decision { get; set; }
    public string? Comments { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

/// <summary>Training requirement defined by the Training reviewer for a hiring request.</summary>
public class TrainingRequirement
{
    public int Id { get; set; }
    public int HiringRequestId { get; set; }
    public string Title { get; set; } = "";
    public TrainingRequirementType Type { get; set; }
    public string? Description { get; set; }
    public int? DurationHours { get; set; }
    public bool IsMandatory { get; set; } = true;
    public int CreatedById { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

// ---------------------------------------------------------------- Jobs

public class Job
{
    public int Id { get; set; }
    public int HiringRequestId { get; set; }
    public HiringRequest? HiringRequest { get; set; }
    public string Title { get; set; } = "";
    public int DepartmentId { get; set; }
    public Department? Department { get; set; }
    public string Description { get; set; } = "";
    public string? Responsibilities { get; set; }
    public string? Qualifications { get; set; }
    public int MinExperienceYears { get; set; }
    public EducationLevel EducationLevel { get; set; }
    public EmploymentType EmploymentType { get; set; }
    public WorkMode WorkMode { get; set; }
    public string Location { get; set; } = "";
    public decimal? SalaryMin { get; set; }
    public decimal? SalaryMax { get; set; }
    public string? Currency { get; set; }
    public int Openings { get; set; } = 1;
    /// <summary>Comma-separated certification names used by screening.</summary>
    public string? RequiredCertifications { get; set; }
    public DateTime? ApplicationDeadline { get; set; }
    public JobStatus Status { get; set; } = JobStatus.Draft;
    public DateTime? PublishedAt { get; set; }
    public DateTime? ClosedAt { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? UpdatedAt { get; set; }
    public int CreatedById { get; set; }
    public AppUser? CreatedBy { get; set; }
    /// <summary>Comma-separated enabled <see cref="ApplicationStage"/> names (per-vacancy pipeline).</summary>
    public string PipelineStages { get; set; } = "";
    public byte[] RowVersion { get; set; } = [];

    public ICollection<JobSkill> Skills { get; set; } = new List<JobSkill>();
    public ICollection<Application> Applications { get; set; } = new List<Application>();
}

public class JobSkill
{
    public int Id { get; set; }
    public int JobId { get; set; }
    public string Name { get; set; } = "";
    public bool IsRequired { get; set; } = true;
}

public class SavedJob
{
    public int CandidateId { get; set; }
    public int JobId { get; set; }
    public Job? Job { get; set; }
    public DateTime SavedAt { get; set; } = DateTime.UtcNow;
}

// ---------------------------------------------------------------- Candidates

public class CandidateProfile
{
    public int UserId { get; set; }
    public AppUser? User { get; set; }
    public string? Phone { get; set; }
    public string? Address { get; set; }
    public string? City { get; set; }
    public string? Country { get; set; }
    public string? Headline { get; set; }
    public string? Summary { get; set; }
    public string? LinkedInUrl { get; set; }
    public string? PortfolioUrl { get; set; }
    public DateTime? UpdatedAt { get; set; }

    public ICollection<CandidateSkill> Skills { get; set; } = new List<CandidateSkill>();
    public ICollection<CandidateEducation> Educations { get; set; } = new List<CandidateEducation>();
    public ICollection<CandidateExperience> Experiences { get; set; } = new List<CandidateExperience>();
    public ICollection<CandidateCertification> Certifications { get; set; } = new List<CandidateCertification>();
    public ICollection<CandidateLanguage> Languages { get; set; } = new List<CandidateLanguage>();
}

public class CandidateSkill
{
    public int Id { get; set; }
    public int CandidateId { get; set; }
    public string Name { get; set; } = "";
}

public class CandidateEducation
{
    public int Id { get; set; }
    public int CandidateId { get; set; }
    public string Institution { get; set; } = "";
    public string Degree { get; set; } = "";
    public string? FieldOfStudy { get; set; }
    public EducationLevel Level { get; set; }
    public int? StartYear { get; set; }
    public int? EndYear { get; set; }
}

public class CandidateExperience
{
    public int Id { get; set; }
    public int CandidateId { get; set; }
    public string Company { get; set; } = "";
    public string Title { get; set; } = "";
    public DateTime? StartDate { get; set; }
    public DateTime? EndDate { get; set; }
    public bool IsCurrent { get; set; }
    public string? Description { get; set; }
}

public class CandidateCertification
{
    public int Id { get; set; }
    public int CandidateId { get; set; }
    public string Name { get; set; } = "";
    public string? Issuer { get; set; }
    public int? Year { get; set; }
}

public class CandidateLanguage
{
    public int Id { get; set; }
    public int CandidateId { get; set; }
    public string Name { get; set; } = "";
    public string? Proficiency { get; set; }
}

/// <summary>Uploaded CV. The file lives outside any public folder under a random name.</summary>
public class CvDocument
{
    public int Id { get; set; }
    public int CandidateId { get; set; }
    public AppUser? Candidate { get; set; }
    public string OriginalFileName { get; set; } = "";
    public string StoredFileName { get; set; } = "";
    public string ContentType { get; set; } = "";
    public long SizeBytes { get; set; }
    public string Sha256 { get; set; } = "";
    public DateTime UploadedAt { get; set; } = DateTime.UtcNow;
    public bool IsCurrent { get; set; } = true;
    public bool IsDeleted { get; set; }
    public CvParseStatus ParseStatus { get; set; } = CvParseStatus.Pending;
    public string? ParseError { get; set; }
    public string? ExtractedText { get; set; }
    /// <summary>JSON of <c>CvParsedData</c>. HR may correct it.</summary>
    public string? ParsedDataJson { get; set; }
    public int? ParsedCorrectedById { get; set; }
    public DateTime? ParsedCorrectedAt { get; set; }
}

// ---------------------------------------------------------------- Applications

public class Application
{
    public int Id { get; set; }
    public int JobId { get; set; }
    public Job? Job { get; set; }
    public int CandidateId { get; set; }
    public AppUser? Candidate { get; set; }
    public int? CvDocumentId { get; set; }
    public CvDocument? CvDocument { get; set; }
    public string? CoverLetter { get; set; }
    public ApplicationStage Stage { get; set; } = ApplicationStage.Applied;
    public DateTime AppliedAt { get; set; } = DateTime.UtcNow;
    public DateTime StageChangedAt { get; set; } = DateTime.UtcNow;
    public DateTime? UpdatedAt { get; set; }
    public byte[] RowVersion { get; set; } = [];

    public ICollection<ApplicationStageHistory> History { get; set; } = new List<ApplicationStageHistory>();
    public ICollection<Interview> Interviews { get; set; } = new List<Interview>();
    public ICollection<ScreeningResult> Screenings { get; set; } = new List<ScreeningResult>();
    public Offer? Offer { get; set; }
}

/// <summary>Every pipeline transition. InternalNote is never shown to candidates.</summary>
public class ApplicationStageHistory
{
    public int Id { get; set; }
    public int ApplicationId { get; set; }
    public ApplicationStage? FromStage { get; set; }
    public ApplicationStage ToStage { get; set; }
    public int? ChangedById { get; set; }
    public AppUser? ChangedBy { get; set; }
    public DateTime ChangedAt { get; set; } = DateTime.UtcNow;
    public string? InternalNote { get; set; }
    public string? Reason { get; set; }
    public string? CandidateMessage { get; set; }
}

/// <summary>Explainable, rule-based screening result. Advisory only — never changes the stage.</summary>
public class ScreeningResult
{
    public int Id { get; set; }
    public int ApplicationId { get; set; }
    public int? CvDocumentId { get; set; }
    public int? RunById { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public string EngineVersion { get; set; } = "";
    public decimal OverallScore { get; set; }
    public decimal SkillsScore { get; set; }
    public decimal ExperienceScore { get; set; }
    public decimal EducationScore { get; set; }
    public decimal? CertificationScore { get; set; }
    public string MatchedSkillsJson { get; set; } = "[]";
    public string MissingSkillsJson { get; set; } = "[]";
    public string ExplanationJson { get; set; } = "[]";
    public int? ReviewedById { get; set; }
    public DateTime? ReviewedAt { get; set; }
    public string? ReviewNote { get; set; }
}

public class Offer
{
    public int Id { get; set; }
    public int ApplicationId { get; set; }
    public decimal? SalaryAmount { get; set; }
    public string? Currency { get; set; }
    public DateTime? StartDate { get; set; }
    public string? Message { get; set; }
    public OfferStatus Status { get; set; } = OfferStatus.Sent;
    public int CreatedById { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? RespondedAt { get; set; }
    public string? CandidateResponseNote { get; set; }
}

// ---------------------------------------------------------------- Interviews

public class Interview
{
    public int Id { get; set; }
    public int ApplicationId { get; set; }
    public Application? Application { get; set; }
    public InterviewType Type { get; set; }
    public int Round { get; set; } = 1;
    public DateTime ScheduledStartUtc { get; set; }
    public int DurationMinutes { get; set; } = 60;
    /// <summary>IANA time zone used to display the interview (e.g. "Africa/Cairo").</summary>
    public string TimeZoneId { get; set; } = "UTC";
    public InterviewMode Mode { get; set; }
    public string? MeetingLink { get; set; }
    public string? Location { get; set; }
    /// <summary>Visible to the candidate.</summary>
    public string? Instructions { get; set; }
    /// <summary>HR only.</summary>
    public string? InternalNotes { get; set; }
    public InterviewStatus Status { get; set; } = InterviewStatus.Scheduled;
    public int RescheduleCount { get; set; }
    public string? CancelReason { get; set; }
    public int CreatedById { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? UpdatedAt { get; set; }

    public ICollection<InterviewInterviewer> Interviewers { get; set; } = new List<InterviewInterviewer>();
    public ICollection<InterviewEvaluation> Evaluations { get; set; } = new List<InterviewEvaluation>();
}

public class InterviewInterviewer
{
    public int InterviewId { get; set; }
    public int InterviewerId { get; set; }
    public AppUser? Interviewer { get; set; }
}

/// <summary>Structured scorecard. Each criterion is scored 1–5.</summary>
public class InterviewEvaluation
{
    public int Id { get; set; }
    public int InterviewId { get; set; }
    public int InterviewerId { get; set; }
    public AppUser? Interviewer { get; set; }
    public int TechnicalScore { get; set; }
    public int CommunicationScore { get; set; }
    public int ProblemSolvingScore { get; set; }
    public int ExperienceScore { get; set; }
    public int JobSuitabilityScore { get; set; }
    public decimal OverallScore { get; set; }
    public Recommendation Recommendation { get; set; }
    public string? Strengths { get; set; }
    public string? Concerns { get; set; }
    public string? Comments { get; set; }
    public DateTime SubmittedAt { get; set; } = DateTime.UtcNow;
    public DateTime? UpdatedAt { get; set; }
}

// ---------------------------------------------------------------- Training

/// <summary>Catalog of courses / certification programs.</summary>
public class TrainingProgram
{
    public int Id { get; set; }
    public string Title { get; set; } = "";
    public string? Description { get; set; }
    public string? Provider { get; set; }
    public int? DurationHours { get; set; }
    public bool IsCertification { get; set; }
    public bool IsActive { get; set; } = true;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

public class TrainingPlan
{
    public int Id { get; set; }
    public string Title { get; set; } = "";
    public string? Description { get; set; }
    public string? Objectives { get; set; }
    public int? HiringRequestId { get; set; }
    public HiringRequest? HiringRequest { get; set; }
    /// <summary>Set when the trainee is a candidate of this system (e.g. a new hire).</summary>
    public int? ApplicationId { get; set; }
    public Application? Application { get; set; }
    /// <summary>Trainee display name (candidate or existing employee).</summary>
    public string TraineeName { get; set; } = "";
    public string? TrainerName { get; set; }
    public DateTime? StartDate { get; set; }
    public DateTime? EndDate { get; set; }
    public TrainingPlanStatus Status { get; set; } = TrainingPlanStatus.Planned;
    public string? Notes { get; set; }
    public int CreatedById { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? UpdatedAt { get; set; }

    public ICollection<TrainingPlanItem> Items { get; set; } = new List<TrainingPlanItem>();
}

public class TrainingPlanItem
{
    public int Id { get; set; }
    public int TrainingPlanId { get; set; }
    public int? TrainingProgramId { get; set; }
    public TrainingProgram? TrainingProgram { get; set; }
    public string Title { get; set; } = "";
    public int SortOrder { get; set; }
    public bool IsCompleted { get; set; }
    public DateTime? CompletedAt { get; set; }
    public string? CertificateReference { get; set; }
}

// ---------------------------------------------------------------- Communication

public class Notification
{
    public int Id { get; set; }
    public int RecipientId { get; set; }
    public NotificationType Type { get; set; }
    public string Title { get; set; } = "";
    public string Message { get; set; } = "";
    /// <summary>App route to open, e.g. "/candidate/applications/12".</summary>
    public string? Link { get; set; }
    public bool IsRead { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? ReadAt { get; set; }
}

public class EmailLog
{
    public int Id { get; set; }
    public string ToEmail { get; set; } = "";
    public string Subject { get; set; } = "";
    public string Body { get; set; } = "";
    public EmailStatus Status { get; set; } = EmailStatus.Pending;
    public string? Error { get; set; }
    public int Attempts { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime? ProcessedAt { get; set; }
}

public class AuditLog
{
    public long Id { get; set; }
    public int? UserId { get; set; }
    public string? UserEmail { get; set; }
    public string Action { get; set; } = "";
    public string? EntityType { get; set; }
    public string? EntityId { get; set; }
    public string? Details { get; set; }
    public string? IpAddress { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}
