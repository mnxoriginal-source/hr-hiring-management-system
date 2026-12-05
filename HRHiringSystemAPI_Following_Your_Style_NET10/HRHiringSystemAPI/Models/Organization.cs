namespace HRHiringSystemAPI.Models;

public class Department
{
    public int Id { get; set; }
    public string Name { get; set; } = "";
    public string? Description { get; set; }
    public bool IsActive { get; set; } = true;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

/// <summary>
/// Configurable approval stage of the hiring-request workflow (OD → Training → Final by default).
/// Admin can deactivate or reorder stages. A reviewer needs <see cref="RequiredPermission"/>.
/// </summary>
public class ApprovalStageDefinition
{
    public int Id { get; set; }
    public string Code { get; set; } = "";
    public string Name { get; set; } = "";
    public int SortOrder { get; set; }
    public string RequiredPermission { get; set; } = "";
    public bool IsActive { get; set; } = true;
}

/// <summary>Key/value system configuration managed by Admin (e.g. screening weights).</summary>
public class SystemSetting
{
    public string Key { get; set; } = "";
    public string Value { get; set; } = "";
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
    public int? UpdatedById { get; set; }
}

public static class StageCodes
{
    public const string OD = "OD";
    public const string Training = "TRAINING";
    public const string Final = "FINAL";
}

public static class SettingKeys
{
    public const string WeightSkills = "Screening.Weight.Skills";
    public const string WeightExperience = "Screening.Weight.Experience";
    public const string WeightEducation = "Screening.Weight.Education";
    public const string WeightCertifications = "Screening.Weight.Certifications";
}
