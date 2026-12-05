using System.Text.Json;
using HRHiringSystemAPI.Data;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HRHiringSystemAPI.Services;

public record ScreeningInput(
    IReadOnlyList<SkillDto> JobSkills, int MinExperienceYears, EducationLevel RequiredEducation,
    IReadOnlyList<string> RequiredCertifications,
    CvParsedData? Cv, string? CvText,
    IReadOnlyList<string> ProfileSkills, double? ProfileYears, EducationLevel? ProfileEducation,
    IReadOnlyList<string> ProfileCertifications,
    ScreeningWeightsDto Weights);

public record ScreeningOutput(
    decimal Overall, decimal Skills, decimal Experience, decimal Education, decimal? Certifications,
    List<string> Matched, List<string> Missing, List<ScreeningCriterionDto> Criteria);

/// <summary>
/// Pluggable screening engine. The default implementation is deterministic and explainable;
/// an AI-assisted engine could be registered later behind the same interface.
/// Engines produce ADVISORY scores only — they never reject or move a candidate.
/// </summary>
public interface IScreeningEngine
{
    string Version { get; }
    ScreeningOutput Evaluate(ScreeningInput input);
}

public class RuleBasedScreeningEngine : IScreeningEngine
{
    public string Version => "rules-1.0";

    public ScreeningOutput Evaluate(ScreeningInput i)
    {
        var criteria = new List<(string Name, decimal? Score, int Weight, string Explanation)>();
        var cvSkills = (i.Cv?.Skills ?? []).Select(SkillCatalog.Canonical).ToList();
        var profileSkills = i.ProfileSkills.Select(SkillCatalog.Canonical).ToList();
        var text = i.CvText ?? "";

        // 1) Skills — required skills count fully, preferred skills count half.
        var matched = new List<string>();
        var missing = new List<string>();
        decimal? skillScore = null;
        if (i.JobSkills.Count > 0)
        {
            decimal earned = 0, possible = 0;
            foreach (var s in i.JobSkills)
            {
                var weight = s.IsRequired ? 1m : 0.5m;
                possible += weight;
                var canonical = SkillCatalog.Canonical(s.Name);
                var found = cvSkills.Any(x => x.Equals(canonical, StringComparison.OrdinalIgnoreCase))
                            || profileSkills.Any(x => x.Equals(canonical, StringComparison.OrdinalIgnoreCase))
                            || (text.Length > 0 && SkillCatalog.TextMentions(text, s.Name));
                if (found) { earned += weight; matched.Add(s.Name); }
                else missing.Add(s.IsRequired ? s.Name : $"{s.Name} (preferred)");
            }
            skillScore = Math.Round(earned / possible * 100, 1);
            var req = i.JobSkills.Count(s => s.IsRequired);
            var reqMatched = i.JobSkills.Count(s => s.IsRequired && matched.Contains(s.Name));
            criteria.Add(("Skills", skillScore, i.Weights.Skills,
                $"{reqMatched} of {req} required skills found" +
                (i.JobSkills.Count > req ? $", {matched.Count - reqMatched} of {i.JobSkills.Count - req} preferred" : "") +
                (missing.Count > 0 ? $". Missing: {string.Join(", ", missing)}." : ". All listed skills found.")));
        }
        else criteria.Add(("Skills", null, i.Weights.Skills, "The vacancy lists no skills, so this criterion is not scored."));

        // 2) Experience — proportional to the vacancy minimum.
        decimal? expScore;
        var years = new[] { i.Cv?.YearsOfExperience, i.ProfileYears }.Where(y => y != null).Max();
        if (i.MinExperienceYears == 0)
        {
            expScore = 100;
            criteria.Add(("Experience", expScore, i.Weights.Experience, "The vacancy has no minimum experience requirement."));
        }
        else if (years == null)
        {
            expScore = 0;
            criteria.Add(("Experience", expScore, i.Weights.Experience,
                $"Requires {i.MinExperienceYears} year(s); experience could not be determined from the CV or profile. HR should verify manually."));
        }
        else
        {
            expScore = Math.Round((decimal)Math.Min(1.0, years.Value / i.MinExperienceYears) * 100, 1);
            criteria.Add(("Experience", expScore, i.Weights.Experience,
                $"About {years.Value:0.#} year(s) detected vs {i.MinExperienceYears} required."));
        }

        // 3) Education — meets level = 100, one level below = 50.
        decimal? eduScore;
        var levels = new[] { i.Cv?.HighestEducation, i.ProfileEducation }.Where(l => l != null).Select(l => l!.Value).ToList();
        var level = levels.Count > 0 ? levels.Max() : (EducationLevel?)null;
        if (i.RequiredEducation == EducationLevel.None)
        {
            eduScore = 100;
            criteria.Add(("Education", eduScore, i.Weights.Education, "The vacancy has no minimum education level."));
        }
        else if (level == null)
        {
            eduScore = 0;
            criteria.Add(("Education", eduScore, i.Weights.Education,
                $"Requires {i.RequiredEducation}; no education level could be detected. HR should verify manually."));
        }
        else
        {
            var gap = (int)i.RequiredEducation - (int)level.Value;
            eduScore = gap <= 0 ? 100 : gap == 1 ? 50 : 0;
            criteria.Add(("Education", eduScore, i.Weights.Education,
                $"Detected {level} vs required {i.RequiredEducation}" + (gap <= 0 ? " (meets requirement)." : " (below requirement).")));
        }

        // 4) Certifications — only scored when the vacancy requires any.
        decimal? certScore = null;
        if (i.RequiredCertifications.Count > 0)
        {
            var have = (i.Cv?.Certifications ?? []).Concat(i.ProfileCertifications).ToList();
            var found = i.RequiredCertifications.Where(rc =>
                have.Any(h => h.Contains(rc, StringComparison.OrdinalIgnoreCase) || rc.Contains(h, StringComparison.OrdinalIgnoreCase))
                || (text.Length > 0 && text.Contains(rc, StringComparison.OrdinalIgnoreCase))).ToList();
            certScore = Math.Round((decimal)found.Count / i.RequiredCertifications.Count * 100, 1);
            var notFound = i.RequiredCertifications.Except(found).ToList();
            criteria.Add(("Certifications", certScore, i.Weights.Certifications,
                $"{found.Count} of {i.RequiredCertifications.Count} required certifications found" +
                (notFound.Count > 0 ? $". Missing: {string.Join(", ", notFound)}." : ".")));
            missing.AddRange(notFound.Select(c => $"Certification: {c}"));
        }
        else criteria.Add(("Certifications", null, i.Weights.Certifications, "The vacancy requires no certifications, so this criterion is not scored."));

        // Weighted average over the criteria that apply; weights of non-applicable criteria are redistributed.
        var scored = criteria.Where(c => c.Score != null && c.Weight > 0).ToList();
        var totalWeight = scored.Sum(c => c.Weight);
        var overall = totalWeight == 0 ? 0 : Math.Round(scored.Sum(c => c.Score!.Value * c.Weight) / totalWeight, 1);
        var effective = criteria.Select(c => new ScreeningCriterionDto(c.Name, c.Score ?? 0,
            c.Score == null || totalWeight == 0 ? 0 : (int)Math.Round(c.Weight * 100m / totalWeight), c.Explanation)).ToList();

        return new ScreeningOutput(overall, skillScore ?? 0, expScore ?? 0, eduScore ?? 0, certScore, matched, missing, effective);
    }
}

public class ScreeningService(
    AppDbContext db, ICurrentUser current, IAuditService audit, IScreeningEngine engine, AdminService admin)
{
    public static ScreeningDto ToDto(ScreeningResult r, string? runBy, string? reviewedBy) => new(
        r.Id, r.CreatedAt, runBy, r.EngineVersion, r.OverallScore, r.SkillsScore, r.ExperienceScore, r.EducationScore,
        r.CertificationScore,
        JsonSerializer.Deserialize<List<string>>(r.MatchedSkillsJson) ?? [],
        JsonSerializer.Deserialize<List<string>>(r.MissingSkillsJson) ?? [],
        JsonSerializer.Deserialize<List<ScreeningCriterionDto>>(r.ExplanationJson, CandidateService.Json) ?? [],
        r.ReviewedAt != null, reviewedBy, r.ReviewedAt, r.ReviewNote);

    /// <summary>Runs screening for an application. <paramref name="system"/> marks automatic runs at apply time.</summary>
    public async Task<ScreeningDto?> RunAsync(int applicationId, bool system, CancellationToken ct)
    {
        var app = await db.Applications.AsNoTracking()
            .Include(a => a.Job).ThenInclude(j => j!.Skills)
            .Include(a => a.CvDocument)
            .FirstOrDefaultAsync(a => a.Id == applicationId, ct) ?? throw ApiException.NotFound("Application");

        if (app.CvDocument == null || app.CvDocument.IsDeleted)
        {
            if (system) return null;
            throw ApiException.Conflict("This application has no CV to screen.", "no_cv");
        }
        if (app.CvDocument.ParseStatus != CvParseStatus.Parsed)
        {
            if (system) return null;
            throw ApiException.Conflict("The CV could not be read automatically. Open the original file, or enter the extracted data manually, then run screening again.", "cv_not_parsed");
        }

        var profile = await db.CandidateProfiles.AsNoTracking()
            .Include(p => p.Skills).Include(p => p.Educations).Include(p => p.Experiences).Include(p => p.Certifications)
            .AsSplitQuery().FirstOrDefaultAsync(p => p.UserId == app.CandidateId, ct);

        var cv = JsonSerializer.Deserialize<CvParsedData>(app.CvDocument.ParsedDataJson ?? "{}", CandidateService.Json);
        double? profileYears = null;
        if (profile?.Experiences.Count > 0)
        {
            var now = DateTime.UtcNow;
            profileYears = Math.Round(profile.Experiences.Where(e => e.StartDate != null)
                .Sum(e => ((e.IsCurrent || e.EndDate == null ? now : e.EndDate.Value) - e.StartDate!.Value).TotalDays) / 365.25, 1);
        }

        var input = new ScreeningInput(
            app.Job!.Skills.Select(s => new SkillDto(s.Name, s.IsRequired)).ToList(),
            app.Job.MinExperienceYears, app.Job.EducationLevel, JobService.SplitCsv(app.Job.RequiredCertifications),
            cv, app.CvDocument.ExtractedText,
            profile?.Skills.Select(s => s.Name).ToList() ?? [],
            profileYears,
            profile?.Educations.Count > 0 ? profile.Educations.Max(e => e.Level) : null,
            profile?.Certifications.Select(c => c.Name).ToList() ?? [],
            await admin.GetWeightsAsync(ct));
        var output = engine.Evaluate(input);

        var result = new ScreeningResult
        {
            ApplicationId = app.Id, CvDocumentId = app.CvDocumentId, RunById = system ? null : current.Id,
            EngineVersion = engine.Version, OverallScore = output.Overall, SkillsScore = output.Skills,
            ExperienceScore = output.Experience, EducationScore = output.Education, CertificationScore = output.Certifications,
            MatchedSkillsJson = JsonSerializer.Serialize(output.Matched),
            MissingSkillsJson = JsonSerializer.Serialize(output.Missing),
            ExplanationJson = JsonSerializer.Serialize(output.Criteria, CandidateService.Json)
        };
        db.ScreeningResults.Add(result);
        audit.Log("screening.run", nameof(Application), app.Id, $"score={output.Overall}; engine={engine.Version}; system={system}");
        await db.SaveChangesAsync(ct);
        var runBy = system ? "System (automatic)" : await db.Users.Where(u => u.Id == current.Id).Select(u => u.FullName).FirstAsync(ct);
        return ToDto(result, runBy, null);
    }

    public async Task<List<ScreeningDto>> HistoryAsync(int applicationId, CancellationToken ct)
    {
        if (!await db.Applications.AnyAsync(a => a.Id == applicationId, ct)) throw ApiException.NotFound("Application");
        var rows = await db.ScreeningResults.AsNoTracking().Where(s => s.ApplicationId == applicationId)
            .OrderByDescending(s => s.CreatedAt).ToListAsync(ct);
        var names = await UserNames(rows.SelectMany(r => new[] { r.RunById, r.ReviewedById }), ct);
        return rows.Select(r => ToDto(r, r.RunById == null ? "System (automatic)" : names.GetValueOrDefault(r.RunById.Value),
            r.ReviewedById == null ? null : names.GetValueOrDefault(r.ReviewedById.Value))).ToList();
    }

    public async Task<ScreeningDto> ReviewAsync(int screeningId, string? note, CancellationToken ct)
    {
        var r = await db.ScreeningResults.FirstOrDefaultAsync(s => s.Id == screeningId, ct) ?? throw ApiException.NotFound("Screening result");
        r.ReviewedById = current.Id;
        r.ReviewedAt = DateTime.UtcNow;
        r.ReviewNote = note.TrimToNull();
        audit.Log("screening.reviewed", nameof(ScreeningResult), r.Id);
        await db.SaveChangesAsync(ct);
        var names = await UserNames([r.RunById, r.ReviewedById], ct);
        return ToDto(r, r.RunById == null ? "System (automatic)" : names.GetValueOrDefault(r.RunById.Value), names.GetValueOrDefault(current.Id));
    }

    private async Task<Dictionary<int, string>> UserNames(IEnumerable<int?> ids, CancellationToken ct)
    {
        var list = ids.Where(i => i != null).Select(i => i!.Value).Distinct().ToList();
        return await db.Users.AsNoTracking().Where(u => list.Contains(u.Id)).ToDictionaryAsync(u => u.Id, u => u.FullName, ct);
    }
}
