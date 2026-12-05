using HRHiringSystemAPI.Models;
using Microsoft.AspNetCore.Identity.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata;

namespace HRHiringSystemAPI.Data;

public class AppDbContext : IdentityDbContext<AppUser, AppRole, int>
{
    public AppDbContext(DbContextOptions<AppDbContext> options) : base(options) { }

    public DbSet<RefreshToken> RefreshTokens => Set<RefreshToken>();
    public DbSet<Department> Departments => Set<Department>();
    public DbSet<ApprovalStageDefinition> ApprovalStages => Set<ApprovalStageDefinition>();
    public DbSet<SystemSetting> SystemSettings => Set<SystemSetting>();
    public DbSet<HiringRequest> HiringRequests => Set<HiringRequest>();
    public DbSet<HiringRequestSkill> HiringRequestSkills => Set<HiringRequestSkill>();
    public DbSet<HiringApproval> HiringApprovals => Set<HiringApproval>();
    public DbSet<TrainingRequirement> TrainingRequirements => Set<TrainingRequirement>();
    public DbSet<Job> Jobs => Set<Job>();
    public DbSet<JobSkill> JobSkills => Set<JobSkill>();
    public DbSet<SavedJob> SavedJobs => Set<SavedJob>();
    public DbSet<CandidateProfile> CandidateProfiles => Set<CandidateProfile>();
    public DbSet<CandidateSkill> CandidateSkills => Set<CandidateSkill>();
    public DbSet<CandidateEducation> CandidateEducations => Set<CandidateEducation>();
    public DbSet<CandidateExperience> CandidateExperiences => Set<CandidateExperience>();
    public DbSet<CandidateCertification> CandidateCertifications => Set<CandidateCertification>();
    public DbSet<CandidateLanguage> CandidateLanguages => Set<CandidateLanguage>();
    public DbSet<CvDocument> CvDocuments => Set<CvDocument>();
    public DbSet<Application> Applications => Set<Application>();
    public DbSet<ApplicationStageHistory> ApplicationStageHistory => Set<ApplicationStageHistory>();
    public DbSet<ScreeningResult> ScreeningResults => Set<ScreeningResult>();
    public DbSet<Offer> Offers => Set<Offer>();
    public DbSet<Interview> Interviews => Set<Interview>();
    public DbSet<InterviewInterviewer> InterviewInterviewers => Set<InterviewInterviewer>();
    public DbSet<InterviewEvaluation> InterviewEvaluations => Set<InterviewEvaluation>();
    public DbSet<TrainingProgram> TrainingPrograms => Set<TrainingProgram>();
    public DbSet<TrainingPlan> TrainingPlans => Set<TrainingPlan>();
    public DbSet<TrainingPlanItem> TrainingPlanItems => Set<TrainingPlanItem>();
    public DbSet<Notification> Notifications => Set<Notification>();
    public DbSet<EmailLog> EmailLogs => Set<EmailLog>();
    public DbSet<AuditLog> AuditLogs => Set<AuditLog>();

    protected override void ConfigureConventions(ModelConfigurationBuilder builder)
    {
        // Store every enum as a readable string.
        builder.Properties<Enum>().HaveConversion<string>().HaveMaxLength(40);
        builder.Properties<decimal>().HavePrecision(18, 2);
    }

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        modelBuilder.ApplyConfigurationsFromAssembly(typeof(AppDbContext).Assembly);

        // Safe default: no cascade deletes between domain tables, so history can never vanish silently.
        // Only cascades configured explicitly (owned child rows such as job skills) are kept.
        // Identity's own tables keep their default behaviour.
        foreach (var fk in modelBuilder.Model.GetEntityTypes()
                     .Where(e => e.ClrType.Namespace == typeof(Job).Namespace)
                     .SelectMany(e => e.GetForeignKeys()))
        {
            var source = ((IConventionForeignKey)fk).GetDeleteBehaviorConfigurationSource();
            if (source != ConfigurationSource.Explicit)
                fk.DeleteBehavior = DeleteBehavior.Restrict;
        }
    }
}
