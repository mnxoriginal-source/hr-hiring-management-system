using System.ComponentModel.DataAnnotations;
using HRHiringSystemAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HRHiringSystemAPI.Helper;

public class PageQuery
{
    [Range(1, int.MaxValue)] public int Page { get; set; } = 1;
    [Range(1, 100)] public int PageSize { get; set; } = 20;
    [MaxLength(100)] public string? Search { get; set; }
    /// <summary>Field name to sort by (endpoint specific).</summary>
    [MaxLength(40)] public string? SortBy { get; set; }
    public bool Desc { get; set; } = true;
}

public record PagedResult<T>(IReadOnlyList<T> Items, int Page, int PageSize, int TotalCount)
{
    public int TotalPages => PageSize == 0 ? 0 : (int)Math.Ceiling(TotalCount / (double)PageSize);
}

public static class QueryExtensions
{
    public static async Task<PagedResult<T>> ToPagedAsync<T>(this IQueryable<T> query, PageQuery q, CancellationToken ct = default)
    {
        var total = await query.CountAsync(ct);
        var items = await query.Skip((q.Page - 1) * q.PageSize).Take(q.PageSize).ToListAsync(ct);
        return new PagedResult<T>(items, q.Page, q.PageSize, total);
    }

    public static string? TrimToNull(this string? value) => string.IsNullOrWhiteSpace(value) ? null : value.Trim();

    /// <summary>Normalizes a list of names: trimmed, distinct (case-insensitive), non-empty.</summary>
    public static List<string> CleanNames(this IEnumerable<string>? names, int max = 50) =>
        (names ?? []).Select(n => n?.Trim() ?? "").Where(n => n.Length > 0 && n.Length <= 100)
            .DistinctBy(n => n.ToLowerInvariant()).Take(max).ToList();
}

public static class PipelineRules
{
    /// <summary>Stages every vacancy must keep.</summary>
    public static readonly ApplicationStage[] Mandatory =
        [ApplicationStage.Applied, ApplicationStage.Hired, ApplicationStage.Rejected, ApplicationStage.Withdrawn];

    public static readonly ApplicationStage[] Terminal =
        [ApplicationStage.Hired, ApplicationStage.Rejected, ApplicationStage.Withdrawn];

    public static bool IsTerminal(ApplicationStage s) => Terminal.Contains(s);

    public static string DefaultPipeline => string.Join(",", Enum.GetNames<ApplicationStage>());

    public static List<ApplicationStage> Parse(string csv) =>
        csv.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .Select(s => Enum.TryParse<ApplicationStage>(s, out var st) ? st : (ApplicationStage?)null)
            .Where(s => s != null).Select(s => s!.Value).Distinct().OrderBy(s => s).ToList();

    public static string Serialize(IEnumerable<ApplicationStage> stages) =>
        string.Join(",", stages.Concat(Mandatory).Distinct().OrderBy(s => s));

    /// <summary>The candidate-facing label. Internal stage names are not exposed to candidates.</summary>
    public static string PublicLabel(ApplicationStage s) => s switch
    {
        ApplicationStage.Applied => "Application received",
        ApplicationStage.InitialScreening or ApplicationStage.UnderReview or ApplicationStage.Shortlisted => "Under review",
        ApplicationStage.HrInterview or ApplicationStage.TechnicalInterview or ApplicationStage.ManagerInterview => "Interviewing",
        ApplicationStage.FinalEvaluation => "Final evaluation",
        ApplicationStage.Offer => "Offer extended",
        ApplicationStage.Hired => "Hired",
        ApplicationStage.Rejected => "Not selected",
        ApplicationStage.Withdrawn => "Withdrawn",
        _ => s.ToString()
    };

    public static ApplicationStage? StageForInterview(InterviewType t) => t switch
    {
        InterviewType.Hr => ApplicationStage.HrInterview,
        InterviewType.Technical => ApplicationStage.TechnicalInterview,
        InterviewType.Manager => ApplicationStage.ManagerInterview,
        _ => null
    };
}
