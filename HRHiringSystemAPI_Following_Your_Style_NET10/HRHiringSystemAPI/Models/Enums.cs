namespace HRHiringSystemAPI.Models;

// All enums are stored as strings in SQL Server (see AppDbContext.ConfigureConventions)
// and serialized as strings in JSON, so the database and API stay readable.

public enum EmploymentType { FullTime, PartTime, Contract, Temporary, Internship }

public enum WorkMode { OnSite, Remote, Hybrid }

/// <summary>Ordered from lowest to highest so levels can be compared.</summary>
public enum EducationLevel { None = 0, HighSchool = 1, Diploma = 2, Bachelor = 3, Master = 4, Doctorate = 5 }

public enum Priority { Low, Medium, High, Critical }

public enum HiringRequestStatus { Draft, InReview, ChangesRequested, Approved, Rejected, Cancelled }

public enum ApprovalDecision { Approved, Rejected, ChangesRequested }

public enum JobStatus { Draft, Published, Unpublished, Closed, Archived }

/// <summary>Recruitment pipeline stages in their natural order.</summary>
public enum ApplicationStage
{
    Applied = 0,
    InitialScreening = 1,
    UnderReview = 2,
    Shortlisted = 3,
    HrInterview = 4,
    TechnicalInterview = 5,
    ManagerInterview = 6,
    FinalEvaluation = 7,
    Offer = 8,
    Hired = 9,
    Rejected = 10,
    Withdrawn = 11
}

public enum CvParseStatus { Pending, Parsed, Failed }

public enum InterviewType { Hr, Technical, Manager, Other }

public enum InterviewMode { Online, InPerson, Phone }

public enum InterviewStatus { Scheduled, Completed, Cancelled }

public enum Recommendation { StrongNoHire, NoHire, Neutral, Hire, StrongHire }

public enum OfferStatus { Sent, Accepted, Declined, Withdrawn }

public enum TrainingRequirementType { Course, Certification, Skill }

public enum TrainingPlanStatus { Planned, InProgress, Completed, Cancelled }

/// <summary>
/// AcceptedByProvider means the SMTP server accepted the message. It does NOT prove
/// delivery to the recipient's inbox; the system never claims more than that.
/// </summary>
public enum EmailStatus { Pending, AcceptedByProvider, Failed, NotConfigured }

public enum NotificationType { Account, Application, Interview, Decision, Training, HiringRequest, System }
