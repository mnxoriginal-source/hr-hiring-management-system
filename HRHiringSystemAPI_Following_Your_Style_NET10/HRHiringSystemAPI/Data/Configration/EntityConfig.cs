using HRHiringSystemAPI.Models;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace HRHiringSystemAPI.Data.Configration;

// Seed timestamps must be constant so migrations stay deterministic.
internal static class SeedClock
{
    public static readonly DateTime At = new(2026, 1, 1, 0, 0, 0, DateTimeKind.Utc);
}

public class AppUserConfig : IEntityTypeConfiguration<AppUser>
{
    public void Configure(EntityTypeBuilder<AppUser> b)
    {
        b.Property(x => x.FullName).HasMaxLength(150).IsRequired();
        b.Property(x => x.Position).HasMaxLength(150);
        b.HasOne(x => x.Department).WithMany().HasForeignKey(x => x.DepartmentId).OnDelete(DeleteBehavior.Restrict);
        b.HasIndex(x => x.IsActive);
    }
}

public class AppRoleConfig : IEntityTypeConfiguration<AppRole>
{
    public void Configure(EntityTypeBuilder<AppRole> b)
    {
        b.HasData(
            new AppRole(Roles.Admin) { Id = 1, NormalizedName = "ADMIN", ConcurrencyStamp = "b3f1c7a2-0001-4a5e-9d7a-000000000001" },
            new AppRole(Roles.HR) { Id = 2, NormalizedName = "HR", ConcurrencyStamp = "b3f1c7a2-0002-4a5e-9d7a-000000000002" },
            new AppRole(Roles.Candidate) { Id = 3, NormalizedName = "CANDIDATE", ConcurrencyStamp = "b3f1c7a2-0003-4a5e-9d7a-000000000003" });
    }
}

public class RefreshTokenConfig : IEntityTypeConfiguration<RefreshToken>
{
    public void Configure(EntityTypeBuilder<RefreshToken> b)
    {
        b.Property(x => x.TokenHash).HasMaxLength(64).IsRequired();
        b.Property(x => x.ReplacedByHash).HasMaxLength(64);
        b.Property(x => x.CreatedByIp).HasMaxLength(64);
        b.HasIndex(x => x.TokenHash).IsUnique();
        b.HasIndex(x => new { x.UserId, x.RevokedAt });
        b.HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class DepartmentConfig : IEntityTypeConfiguration<Department>
{
    public void Configure(EntityTypeBuilder<Department> b)
    {
        b.Property(x => x.Name).HasMaxLength(100).IsRequired();
        b.Property(x => x.Description).HasMaxLength(500);
        b.HasIndex(x => x.Name).IsUnique();
        b.HasData(
            new Department { Id = 1, Name = "Human Resources", CreatedAt = SeedClock.At },
            new Department { Id = 2, Name = "Engineering", CreatedAt = SeedClock.At },
            new Department { Id = 3, Name = "Finance", CreatedAt = SeedClock.At },
            new Department { Id = 4, Name = "Sales & Marketing", CreatedAt = SeedClock.At },
            new Department { Id = 5, Name = "Operations", CreatedAt = SeedClock.At });
    }
}

public class ApprovalStageConfig : IEntityTypeConfiguration<ApprovalStageDefinition>
{
    public void Configure(EntityTypeBuilder<ApprovalStageDefinition> b)
    {
        b.ToTable("ApprovalStages");
        b.Property(x => x.Code).HasMaxLength(30).IsRequired();
        b.Property(x => x.Name).HasMaxLength(100).IsRequired();
        b.Property(x => x.RequiredPermission).HasMaxLength(100).IsRequired();
        b.HasIndex(x => x.Code).IsUnique();
        b.HasData(
            new ApprovalStageDefinition { Id = 1, Code = StageCodes.OD, Name = "Organization Development Review", SortOrder = 1, RequiredPermission = Permissions.ReviewOD },
            new ApprovalStageDefinition { Id = 2, Code = StageCodes.Training, Name = "Training Review", SortOrder = 2, RequiredPermission = Permissions.ReviewTraining },
            new ApprovalStageDefinition { Id = 3, Code = StageCodes.Final, Name = "Final Hiring Approval", SortOrder = 3, RequiredPermission = Permissions.FinalApprove });
    }
}

public class SystemSettingConfig : IEntityTypeConfiguration<SystemSetting>
{
    public void Configure(EntityTypeBuilder<SystemSetting> b)
    {
        b.HasKey(x => x.Key);
        b.Property(x => x.Key).HasMaxLength(100);
        b.Property(x => x.Value).HasMaxLength(1000).IsRequired();
        b.HasData(
            new SystemSetting { Key = SettingKeys.WeightSkills, Value = "50", UpdatedAt = SeedClock.At },
            new SystemSetting { Key = SettingKeys.WeightExperience, Value = "25", UpdatedAt = SeedClock.At },
            new SystemSetting { Key = SettingKeys.WeightEducation, Value = "15", UpdatedAt = SeedClock.At },
            new SystemSetting { Key = SettingKeys.WeightCertifications, Value = "10", UpdatedAt = SeedClock.At });
    }
}

public class HiringRequestConfig : IEntityTypeConfiguration<HiringRequest>
{
    public void Configure(EntityTypeBuilder<HiringRequest> b)
    {
        b.Property(x => x.Title).HasMaxLength(150).IsRequired();
        b.Property(x => x.Location).HasMaxLength(150).IsRequired();
        b.Property(x => x.Description).HasMaxLength(4000).IsRequired();
        b.Property(x => x.Responsibilities).HasMaxLength(4000);
        b.Property(x => x.Qualifications).HasMaxLength(4000);
        b.Property(x => x.Reason).HasMaxLength(2000).IsRequired();
        b.Property(x => x.Currency).HasMaxLength(3);
        b.Property(x => x.RowVersion).IsRowVersion();
        b.HasIndex(x => x.Status);
        b.HasIndex(x => x.CreatedAt);
        b.HasOne(x => x.Department).WithMany().HasForeignKey(x => x.DepartmentId);
        b.HasOne(x => x.CurrentStage).WithMany().HasForeignKey(x => x.CurrentStageId);
        b.HasOne(x => x.CreatedBy).WithMany().HasForeignKey(x => x.CreatedById);
        b.HasMany(x => x.Skills).WithOne().HasForeignKey(x => x.HiringRequestId).OnDelete(DeleteBehavior.Cascade);
        b.HasMany(x => x.Approvals).WithOne(x => x.HiringRequest).HasForeignKey(x => x.HiringRequestId);
        b.HasMany(x => x.TrainingRequirements).WithOne().HasForeignKey(x => x.HiringRequestId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class HiringRequestSkillConfig : IEntityTypeConfiguration<HiringRequestSkill>
{
    public void Configure(EntityTypeBuilder<HiringRequestSkill> b) => b.Property(x => x.Name).HasMaxLength(100).IsRequired();
}

public class HiringApprovalConfig : IEntityTypeConfiguration<HiringApproval>
{
    public void Configure(EntityTypeBuilder<HiringApproval> b)
    {
        b.Property(x => x.Comments).HasMaxLength(2000);
        b.HasOne(x => x.Stage).WithMany().HasForeignKey(x => x.StageId);
        b.HasOne(x => x.Reviewer).WithMany().HasForeignKey(x => x.ReviewerId);
        b.HasIndex(x => new { x.HiringRequestId, x.CreatedAt });
    }
}

public class TrainingRequirementConfig : IEntityTypeConfiguration<TrainingRequirement>
{
    public void Configure(EntityTypeBuilder<TrainingRequirement> b)
    {
        b.Property(x => x.Title).HasMaxLength(200).IsRequired();
        b.Property(x => x.Description).HasMaxLength(2000);
    }
}

public class JobConfig : IEntityTypeConfiguration<Job>
{
    public void Configure(EntityTypeBuilder<Job> b)
    {
        b.Property(x => x.Title).HasMaxLength(150).IsRequired();
        b.Property(x => x.Location).HasMaxLength(150).IsRequired();
        b.Property(x => x.Description).HasMaxLength(4000).IsRequired();
        b.Property(x => x.Responsibilities).HasMaxLength(4000);
        b.Property(x => x.Qualifications).HasMaxLength(4000);
        b.Property(x => x.RequiredCertifications).HasMaxLength(1000);
        b.Property(x => x.Currency).HasMaxLength(3);
        b.Property(x => x.PipelineStages).HasMaxLength(400).IsRequired();
        b.Property(x => x.RowVersion).IsRowVersion();
        b.HasIndex(x => new { x.Status, x.ApplicationDeadline });
        b.HasIndex(x => x.DepartmentId);
        b.HasOne(x => x.HiringRequest).WithMany(x => x.Jobs).HasForeignKey(x => x.HiringRequestId);
        b.HasOne(x => x.Department).WithMany().HasForeignKey(x => x.DepartmentId);
        b.HasOne(x => x.CreatedBy).WithMany().HasForeignKey(x => x.CreatedById);
        b.HasMany(x => x.Skills).WithOne().HasForeignKey(x => x.JobId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class JobSkillConfig : IEntityTypeConfiguration<JobSkill>
{
    public void Configure(EntityTypeBuilder<JobSkill> b)
    {
        b.Property(x => x.Name).HasMaxLength(100).IsRequired();
        b.HasIndex(x => x.Name);
    }
}

public class SavedJobConfig : IEntityTypeConfiguration<SavedJob>
{
    public void Configure(EntityTypeBuilder<SavedJob> b)
    {
        b.HasKey(x => new { x.CandidateId, x.JobId });
        b.HasOne<AppUser>().WithMany().HasForeignKey(x => x.CandidateId);
        b.HasOne(x => x.Job).WithMany().HasForeignKey(x => x.JobId);
    }
}

public class CandidateProfileConfig : IEntityTypeConfiguration<CandidateProfile>
{
    public void Configure(EntityTypeBuilder<CandidateProfile> b)
    {
        b.HasKey(x => x.UserId);
        b.HasOne(x => x.User).WithOne(x => x.CandidateProfile).HasForeignKey<CandidateProfile>(x => x.UserId);
        b.Property(x => x.Phone).HasMaxLength(30);
        b.Property(x => x.Address).HasMaxLength(300);
        b.Property(x => x.City).HasMaxLength(100);
        b.Property(x => x.Country).HasMaxLength(100);
        b.Property(x => x.Headline).HasMaxLength(200);
        b.Property(x => x.Summary).HasMaxLength(4000);
        b.Property(x => x.LinkedInUrl).HasMaxLength(300);
        b.Property(x => x.PortfolioUrl).HasMaxLength(300);
        b.HasMany(x => x.Skills).WithOne().HasForeignKey(x => x.CandidateId).OnDelete(DeleteBehavior.Cascade);
        b.HasMany(x => x.Educations).WithOne().HasForeignKey(x => x.CandidateId).OnDelete(DeleteBehavior.Cascade);
        b.HasMany(x => x.Experiences).WithOne().HasForeignKey(x => x.CandidateId).OnDelete(DeleteBehavior.Cascade);
        b.HasMany(x => x.Certifications).WithOne().HasForeignKey(x => x.CandidateId).OnDelete(DeleteBehavior.Cascade);
        b.HasMany(x => x.Languages).WithOne().HasForeignKey(x => x.CandidateId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class CandidateChildConfig :
    IEntityTypeConfiguration<CandidateSkill>, IEntityTypeConfiguration<CandidateEducation>,
    IEntityTypeConfiguration<CandidateExperience>, IEntityTypeConfiguration<CandidateCertification>,
    IEntityTypeConfiguration<CandidateLanguage>
{
    public void Configure(EntityTypeBuilder<CandidateSkill> b) => b.Property(x => x.Name).HasMaxLength(100).IsRequired();

    public void Configure(EntityTypeBuilder<CandidateEducation> b)
    {
        b.Property(x => x.Institution).HasMaxLength(200).IsRequired();
        b.Property(x => x.Degree).HasMaxLength(200).IsRequired();
        b.Property(x => x.FieldOfStudy).HasMaxLength(200);
    }

    public void Configure(EntityTypeBuilder<CandidateExperience> b)
    {
        b.Property(x => x.Company).HasMaxLength(200).IsRequired();
        b.Property(x => x.Title).HasMaxLength(200).IsRequired();
        b.Property(x => x.Description).HasMaxLength(2000);
    }

    public void Configure(EntityTypeBuilder<CandidateCertification> b)
    {
        b.Property(x => x.Name).HasMaxLength(200).IsRequired();
        b.Property(x => x.Issuer).HasMaxLength(200);
    }

    public void Configure(EntityTypeBuilder<CandidateLanguage> b)
    {
        b.Property(x => x.Name).HasMaxLength(100).IsRequired();
        b.Property(x => x.Proficiency).HasMaxLength(50);
    }
}

public class CvDocumentConfig : IEntityTypeConfiguration<CvDocument>
{
    public void Configure(EntityTypeBuilder<CvDocument> b)
    {
        b.Property(x => x.OriginalFileName).HasMaxLength(255).IsRequired();
        b.Property(x => x.StoredFileName).HasMaxLength(100).IsRequired();
        b.Property(x => x.ContentType).HasMaxLength(100).IsRequired();
        b.Property(x => x.Sha256).HasMaxLength(64).IsRequired();
        b.Property(x => x.ParseError).HasMaxLength(500);
        b.HasIndex(x => new { x.CandidateId, x.IsCurrent });
        b.HasOne(x => x.Candidate).WithMany().HasForeignKey(x => x.CandidateId);
    }
}

public class ApplicationConfig : IEntityTypeConfiguration<Application>
{
    public void Configure(EntityTypeBuilder<Application> b)
    {
        b.Property(x => x.CoverLetter).HasMaxLength(4000);
        b.Property(x => x.RowVersion).IsRowVersion();
        // One application per candidate per vacancy, enforced by the database (no race conditions).
        b.HasIndex(x => new { x.JobId, x.CandidateId }).IsUnique();
        b.HasIndex(x => x.Stage);
        b.HasIndex(x => x.CandidateId);
        b.HasIndex(x => x.AppliedAt);
        b.HasOne(x => x.Job).WithMany(x => x.Applications).HasForeignKey(x => x.JobId);
        b.HasOne(x => x.Candidate).WithMany().HasForeignKey(x => x.CandidateId);
        b.HasOne(x => x.CvDocument).WithMany().HasForeignKey(x => x.CvDocumentId);
        b.HasMany(x => x.History).WithOne().HasForeignKey(x => x.ApplicationId);
        b.HasMany(x => x.Screenings).WithOne().HasForeignKey(x => x.ApplicationId);
        b.HasOne(x => x.Offer).WithOne().HasForeignKey<Offer>(x => x.ApplicationId);
    }
}

public class ApplicationStageHistoryConfig : IEntityTypeConfiguration<ApplicationStageHistory>
{
    public void Configure(EntityTypeBuilder<ApplicationStageHistory> b)
    {
        b.Property(x => x.InternalNote).HasMaxLength(2000);
        b.Property(x => x.Reason).HasMaxLength(1000);
        b.Property(x => x.CandidateMessage).HasMaxLength(1000);
        b.HasIndex(x => new { x.ApplicationId, x.ChangedAt });
        b.HasOne(x => x.ChangedBy).WithMany().HasForeignKey(x => x.ChangedById);
    }
}

public class ScreeningResultConfig : IEntityTypeConfiguration<ScreeningResult>
{
    public void Configure(EntityTypeBuilder<ScreeningResult> b)
    {
        b.Property(x => x.EngineVersion).HasMaxLength(50).IsRequired();
        foreach (var p in new[] { nameof(ScreeningResult.OverallScore), nameof(ScreeningResult.SkillsScore), nameof(ScreeningResult.ExperienceScore), nameof(ScreeningResult.EducationScore), nameof(ScreeningResult.CertificationScore) })
            b.Property(p).HasPrecision(5, 2);
        b.Property(x => x.ReviewNote).HasMaxLength(2000);
        b.HasIndex(x => new { x.ApplicationId, x.CreatedAt });
        b.HasOne<CvDocument>().WithMany().HasForeignKey(x => x.CvDocumentId);
    }
}

public class OfferConfig : IEntityTypeConfiguration<Offer>
{
    public void Configure(EntityTypeBuilder<Offer> b)
    {
        b.Property(x => x.Currency).HasMaxLength(3);
        b.Property(x => x.Message).HasMaxLength(2000);
        b.Property(x => x.CandidateResponseNote).HasMaxLength(1000);
        b.HasIndex(x => x.ApplicationId).IsUnique();
    }
}

public class InterviewConfig : IEntityTypeConfiguration<Interview>
{
    public void Configure(EntityTypeBuilder<Interview> b)
    {
        b.Property(x => x.TimeZoneId).HasMaxLength(64).IsRequired();
        b.Property(x => x.MeetingLink).HasMaxLength(500);
        b.Property(x => x.Location).HasMaxLength(300);
        b.Property(x => x.Instructions).HasMaxLength(2000);
        b.Property(x => x.InternalNotes).HasMaxLength(2000);
        b.Property(x => x.CancelReason).HasMaxLength(500);
        b.HasIndex(x => x.ScheduledStartUtc);
        b.HasIndex(x => x.ApplicationId);
        b.HasOne(x => x.Application).WithMany(x => x.Interviews).HasForeignKey(x => x.ApplicationId);
        b.HasMany(x => x.Interviewers).WithOne().HasForeignKey(x => x.InterviewId).OnDelete(DeleteBehavior.Cascade);
        b.HasMany(x => x.Evaluations).WithOne().HasForeignKey(x => x.InterviewId);
    }
}

public class InterviewInterviewerConfig : IEntityTypeConfiguration<InterviewInterviewer>
{
    public void Configure(EntityTypeBuilder<InterviewInterviewer> b)
    {
        b.HasKey(x => new { x.InterviewId, x.InterviewerId });
        b.HasOne(x => x.Interviewer).WithMany().HasForeignKey(x => x.InterviewerId);
    }
}

public class InterviewEvaluationConfig : IEntityTypeConfiguration<InterviewEvaluation>
{
    public void Configure(EntityTypeBuilder<InterviewEvaluation> b)
    {
        b.Property(x => x.OverallScore).HasPrecision(4, 2);
        b.Property(x => x.Strengths).HasMaxLength(2000);
        b.Property(x => x.Concerns).HasMaxLength(2000);
        b.Property(x => x.Comments).HasMaxLength(4000);
        b.HasIndex(x => new { x.InterviewId, x.InterviewerId }).IsUnique();
        b.HasOne(x => x.Interviewer).WithMany().HasForeignKey(x => x.InterviewerId);
        b.ToTable(t =>
        {
            foreach (var c in new[] { "TechnicalScore", "CommunicationScore", "ProblemSolvingScore", "ExperienceScore", "JobSuitabilityScore" })
                t.HasCheckConstraint($"CK_InterviewEvaluation_{c}", $"[{c}] BETWEEN 1 AND 5");
        });
    }
}

public class TrainingProgramConfig : IEntityTypeConfiguration<TrainingProgram>
{
    public void Configure(EntityTypeBuilder<TrainingProgram> b)
    {
        b.Property(x => x.Title).HasMaxLength(200).IsRequired();
        b.Property(x => x.Description).HasMaxLength(2000);
        b.Property(x => x.Provider).HasMaxLength(200);
    }
}

public class TrainingPlanConfig : IEntityTypeConfiguration<TrainingPlan>
{
    public void Configure(EntityTypeBuilder<TrainingPlan> b)
    {
        b.Property(x => x.Title).HasMaxLength(200).IsRequired();
        b.Property(x => x.Description).HasMaxLength(2000);
        b.Property(x => x.Objectives).HasMaxLength(2000);
        b.Property(x => x.TraineeName).HasMaxLength(150).IsRequired();
        b.Property(x => x.TrainerName).HasMaxLength(150);
        b.Property(x => x.Notes).HasMaxLength(2000);
        b.HasIndex(x => x.Status);
        b.HasOne(x => x.HiringRequest).WithMany().HasForeignKey(x => x.HiringRequestId);
        b.HasOne(x => x.Application).WithMany().HasForeignKey(x => x.ApplicationId);
        b.HasMany(x => x.Items).WithOne().HasForeignKey(x => x.TrainingPlanId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class TrainingPlanItemConfig : IEntityTypeConfiguration<TrainingPlanItem>
{
    public void Configure(EntityTypeBuilder<TrainingPlanItem> b)
    {
        b.Property(x => x.Title).HasMaxLength(200).IsRequired();
        b.Property(x => x.CertificateReference).HasMaxLength(200);
        b.HasOne(x => x.TrainingProgram).WithMany().HasForeignKey(x => x.TrainingProgramId);
    }
}

public class NotificationConfig : IEntityTypeConfiguration<Notification>
{
    public void Configure(EntityTypeBuilder<Notification> b)
    {
        b.Property(x => x.Title).HasMaxLength(200).IsRequired();
        b.Property(x => x.Message).HasMaxLength(1000).IsRequired();
        b.Property(x => x.Link).HasMaxLength(300);
        b.HasIndex(x => new { x.RecipientId, x.IsRead, x.CreatedAt });
        b.HasOne<AppUser>().WithMany().HasForeignKey(x => x.RecipientId);
    }
}

public class EmailLogConfig : IEntityTypeConfiguration<EmailLog>
{
    public void Configure(EntityTypeBuilder<EmailLog> b)
    {
        b.Property(x => x.ToEmail).HasMaxLength(256).IsRequired();
        b.Property(x => x.Subject).HasMaxLength(300).IsRequired();
        b.Property(x => x.Body).HasMaxLength(4000).IsRequired();
        b.Property(x => x.Error).HasMaxLength(1000);
        b.HasIndex(x => x.Status);
    }
}

public class AuditLogConfig : IEntityTypeConfiguration<AuditLog>
{
    public void Configure(EntityTypeBuilder<AuditLog> b)
    {
        b.Property(x => x.UserEmail).HasMaxLength(256);
        b.Property(x => x.Action).HasMaxLength(100).IsRequired();
        b.Property(x => x.EntityType).HasMaxLength(100);
        b.Property(x => x.EntityId).HasMaxLength(50);
        b.Property(x => x.Details).HasMaxLength(2000);
        b.Property(x => x.IpAddress).HasMaxLength(64);
        b.HasIndex(x => x.CreatedAt);
        b.HasIndex(x => new { x.EntityType, x.EntityId });
        b.HasIndex(x => x.UserId);
    }
}
