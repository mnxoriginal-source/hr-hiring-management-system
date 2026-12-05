using System.Globalization;
using ClosedXML.Excel;
using HRHiringSystemAPI.Data;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using Microsoft.EntityFrameworkCore;
using MigraDoc.DocumentObjectModel;
using MigraDoc.DocumentObjectModel.Tables;
using MigraDoc.Rendering;
using PdfSharp.Fonts;

namespace HRHiringSystemAPI.Services;

/// <summary>
/// Builds tabular reports from live data. One <see cref="ReportDto"/> feeds the screen, the Excel export
/// and the PDF export, so the three can never disagree.
/// </summary>
public class ReportService(AppDbContext db, ICurrentUser current, IAuditService audit)
{
    private const int MaxRows = 5000;
    private static string D(DateTime? d) => d?.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture) ?? "";
    private static string N(decimal? v) => v?.ToString("0.#", CultureInfo.InvariantCulture) ?? "";

    public async Task<ReportDto> BuildAsync(ReportQuery q, CancellationToken ct)
    {
        if (q.From != null && q.To != null && q.To < q.From) throw ApiException.Validation("to", "'To' cannot be before 'From'.");
        var from = q.From ?? DateTime.UtcNow.AddDays(-90);
        var to = (q.To ?? DateTime.UtcNow).Date.AddDays(1); // inclusive end date

        var (title, columns, rows, summary) = q.Type switch
        {
            ReportType.Pipeline => await PipelineAsync(q, from, to, ct),
            ReportType.HiringRequests => await HiringRequestsAsync(q, from, to, ct),
            ReportType.Interviews => await InterviewsAsync(q, from, to, ct),
            ReportType.Hires => await HiresAsync(q, from, to, ct),
            ReportType.Training => await TrainingAsync(from, to, ct),
            ReportType.Jobs => await JobsAsync(q, from, to, ct),
            _ => throw ApiException.Validation("type", "Unknown report type.")
        };

        var filters = new List<string> { $"{D(from)} to {D(to.AddDays(-1))}" };
        if (q.DepartmentId != null)
            filters.Add("Department: " + (await db.Departments.Where(d => d.Id == q.DepartmentId).Select(d => d.Name).FirstOrDefaultAsync(ct) ?? "?"));
        if (q.JobId != null)
            filters.Add("Job: " + (await db.Jobs.Where(j => j.Id == q.JobId).Select(j => j.Title).FirstOrDefaultAsync(ct) ?? "?"));
        var me = await db.Users.Where(u => u.Id == current.Id).Select(u => u.FullName).FirstOrDefaultAsync(ct) ?? "";

        audit.Log("report.generated", "Report", q.Type.ToString(), string.Join("; ", filters));
        await db.SaveChangesAsync(ct);
        return new ReportDto(q.Type, title, string.Join(" · ", filters), DateTime.UtcNow, me, columns, rows, summary);
    }

    private IQueryable<Application> Apps(ReportQuery q)
    {
        var a = db.Applications.AsNoTracking();
        if (q.DepartmentId != null) a = a.Where(x => x.Job!.DepartmentId == q.DepartmentId);
        if (q.JobId != null) a = a.Where(x => x.JobId == q.JobId);
        return a;
    }

    private async Task<(string, List<string>, List<IReadOnlyList<string>>, List<ChartPoint>)> PipelineAsync(
        ReportQuery q, DateTime from, DateTime to, CancellationToken ct)
    {
        var data = await Apps(q).Where(a => a.AppliedAt >= from && a.AppliedAt < to)
            .OrderByDescending(a => a.AppliedAt).Take(MaxRows)
            .Select(a => new
            {
                a.Id, Candidate = a.Candidate!.FullName, Job = a.Job!.Title, Dept = a.Job.Department!.Name, a.Stage, a.AppliedAt,
                a.StageChangedAt,
                Score = a.Screenings.OrderByDescending(s => s.CreatedAt).Select(s => (decimal?)s.OverallScore).FirstOrDefault(),
                Interviews = a.Interviews.Count(i => i.Status != InterviewStatus.Cancelled)
            }).ToListAsync(ct);
        var rows = data.Select(a => (IReadOnlyList<string>)
        [
            a.Id.ToString(), a.Candidate, a.Job, a.Dept, a.Stage.ToString(), D(a.AppliedAt), D(a.StageChangedAt), N(a.Score),
            a.Interviews.ToString()
        ]).ToList();
        var summary = new List<ChartPoint> { new("Applications", data.Count) };
        summary.AddRange(data.GroupBy(a => a.Stage).OrderBy(g => g.Key).Select(g => new ChartPoint(g.Key.ToString(), g.Count())));
        return ("Recruitment pipeline", ["#", "Candidate", "Job", "Department", "Stage", "Applied", "Last change", "Screening %", "Interviews"], rows, summary);
    }

    private async Task<(string, List<string>, List<IReadOnlyList<string>>, List<ChartPoint>)> HiringRequestsAsync(
        ReportQuery q, DateTime from, DateTime to, CancellationToken ct)
    {
        var h = db.HiringRequests.AsNoTracking().Where(x => x.CreatedAt >= from && x.CreatedAt < to);
        if (q.DepartmentId != null) h = h.Where(x => x.DepartmentId == q.DepartmentId);
        var data = await h.OrderByDescending(x => x.CreatedAt).Take(MaxRows).Select(x => new
        {
            x.Id, x.Title, Dept = x.Department!.Name, x.Headcount, x.Priority, x.Status,
            Stage = x.CurrentStage != null ? x.CurrentStage.Name : null, By = x.CreatedBy!.FullName, x.CreatedAt, x.SubmittedAt,
            x.DecidedAt, Jobs = x.Jobs.Count
        }).ToListAsync(ct);
        var rows = data.Select(x => (IReadOnlyList<string>)
        [
            x.Id.ToString(), x.Title, x.Dept, x.Headcount.ToString(), x.Priority.ToString(), x.Status.ToString(), x.Stage ?? "",
            x.By, D(x.CreatedAt), D(x.SubmittedAt), D(x.DecidedAt), x.Jobs.ToString()
        ]).ToList();
        var decided = data.Where(x => x.SubmittedAt != null && x.DecidedAt != null).ToList();
        var summary = new List<ChartPoint> { new("Requests", data.Count), new("Headcount requested", data.Sum(x => x.Headcount)) };
        if (decided.Count > 0)
            summary.Add(new("Avg. days to decision", Math.Round(decided.Average(x => (x.DecidedAt!.Value - x.SubmittedAt!.Value).TotalDays), 1)));
        summary.AddRange(data.GroupBy(x => x.Status).Select(g => new ChartPoint(g.Key.ToString(), g.Count())));
        return ("Hiring requests", ["#", "Title", "Department", "Headcount", "Priority", "Status", "Current stage", "Requested by", "Created", "Submitted", "Decided", "Vacancies"], rows, summary);
    }

    private async Task<(string, List<string>, List<IReadOnlyList<string>>, List<ChartPoint>)> InterviewsAsync(
        ReportQuery q, DateTime from, DateTime to, CancellationToken ct)
    {
        var i = db.Interviews.AsNoTracking().Where(x => x.ScheduledStartUtc >= from && x.ScheduledStartUtc < to);
        if (q.DepartmentId != null) i = i.Where(x => x.Application!.Job!.DepartmentId == q.DepartmentId);
        if (q.JobId != null) i = i.Where(x => x.Application!.JobId == q.JobId);
        var data = await i.OrderByDescending(x => x.ScheduledStartUtc).Take(MaxRows).Select(x => new
        {
            x.Id, Candidate = x.Application!.Candidate!.FullName, Job = x.Application.Job!.Title, x.Type, x.Round,
            x.ScheduledStartUtc, x.Mode, x.Status,
            Interviewers = x.Interviewers.Count, Evaluations = x.Evaluations.Count,
            Avg = x.Evaluations.Any() ? (decimal?)x.Evaluations.Average(e => e.OverallScore) : null
        }).ToListAsync(ct);
        var rows = data.Select(x => (IReadOnlyList<string>)
        [
            x.Id.ToString(), x.Candidate, x.Job, x.Type.ToString(), x.Round.ToString(),
            x.ScheduledStartUtc.ToString("yyyy-MM-dd HH:mm", CultureInfo.InvariantCulture) + " UTC", x.Mode.ToString(), x.Status.ToString(),
            $"{x.Evaluations}/{x.Interviewers}", x.Avg?.ToString("0.00", CultureInfo.InvariantCulture) ?? ""
        ]).ToList();
        var summary = new List<ChartPoint> { new("Interviews", data.Count) };
        summary.AddRange(data.GroupBy(x => x.Status).Select(g => new ChartPoint(g.Key.ToString(), g.Count())));
        var scored = data.Where(x => x.Avg != null).ToList();
        if (scored.Count > 0) summary.Add(new("Avg. score (1-5)", Math.Round((double)scored.Average(x => x.Avg!.Value), 2)));
        return ("Interviews & scorecards", ["#", "Candidate", "Job", "Type", "Round", "Scheduled", "Mode", "Status", "Scorecards", "Avg. score"], rows, summary);
    }

    private async Task<(string, List<string>, List<IReadOnlyList<string>>, List<ChartPoint>)> HiresAsync(
        ReportQuery q, DateTime from, DateTime to, CancellationToken ct)
    {
        var data = await db.ApplicationStageHistory.AsNoTracking()
            .Where(h => h.ToStage == ApplicationStage.Hired && h.ChangedAt >= from && h.ChangedAt < to)
            .Join(Apps(q), h => h.ApplicationId, a => a.Id, (h, a) => new
            {
                a.Id, Candidate = a.Candidate!.FullName, Job = a.Job!.Title, Dept = a.Job.Department!.Name, a.AppliedAt, HiredAt = h.ChangedAt,
                Salary = a.Offer != null ? a.Offer.SalaryAmount : null, Currency = a.Offer != null ? a.Offer.Currency : null,
                Start = a.Offer != null ? a.Offer.StartDate : null
            })
            .OrderByDescending(x => x.HiredAt).Take(MaxRows).ToListAsync(ct);
        var rows = data.Select(x => (IReadOnlyList<string>)
        [
            x.Id.ToString(), x.Candidate, x.Job, x.Dept, D(x.AppliedAt), D(x.HiredAt),
            Math.Round((x.HiredAt - x.AppliedAt).TotalDays).ToString(CultureInfo.InvariantCulture),
            x.Salary == null ? "" : $"{N(x.Salary)} {x.Currency}".Trim(), D(x.Start)
        ]).ToList();
        var summary = new List<ChartPoint> { new("Hires", data.Count) };
        if (data.Count > 0) summary.Add(new("Avg. days to hire", Math.Round(data.Average(x => (x.HiredAt - x.AppliedAt).TotalDays), 1)));
        var offers = await Apps(q).Where(a => a.Offer != null && a.Offer.CreatedAt >= from && a.Offer.CreatedAt < to)
            .Select(a => a.Offer!.Status).ToListAsync(ct);
        if (offers.Count > 0)
            summary.Add(new("Offer acceptance %", Math.Round(100.0 * offers.Count(s => s == OfferStatus.Accepted) /
                Math.Max(1, offers.Count(s => s is OfferStatus.Accepted or OfferStatus.Declined)), 1)));
        return ("Hires & time to hire", ["#", "Candidate", "Job", "Department", "Applied", "Hired", "Days to hire", "Offer salary", "Start date"], rows, summary);
    }

    private async Task<(string, List<string>, List<IReadOnlyList<string>>, List<ChartPoint>)> TrainingAsync(
        DateTime from, DateTime to, CancellationToken ct)
    {
        var data = await db.TrainingPlans.AsNoTracking().Where(p => p.CreatedAt >= from && p.CreatedAt < to)
            .OrderByDescending(p => p.CreatedAt).Take(MaxRows).Select(p => new
            {
                p.Id, p.Title, p.TraineeName, p.TrainerName, Request = p.HiringRequest != null ? p.HiringRequest.Title : null,
                p.StartDate, p.EndDate, p.Status, Items = p.Items.Count, Done = p.Items.Count(i => i.IsCompleted)
            }).ToListAsync(ct);
        var rows = data.Select(p => (IReadOnlyList<string>)
        [
            p.Id.ToString(), p.Title, p.TraineeName, p.TrainerName ?? "", p.Request ?? "", D(p.StartDate), D(p.EndDate),
            p.Status.ToString(), $"{p.Done}/{p.Items}", p.Items == 0 ? "0%" : $"{Math.Round(100.0 * p.Done / p.Items)}%"
        ]).ToList();
        var summary = new List<ChartPoint> { new("Plans", data.Count) };
        summary.AddRange(data.GroupBy(p => p.Status).Select(g => new ChartPoint(g.Key.ToString(), g.Count())));
        return ("Training plans", ["#", "Plan", "Trainee", "Trainer", "Hiring request", "Start", "End", "Status", "Items done", "Progress"], rows, summary);
    }

    private async Task<(string, List<string>, List<IReadOnlyList<string>>, List<ChartPoint>)> JobsAsync(
        ReportQuery q, DateTime from, DateTime to, CancellationToken ct)
    {
        var j = db.Jobs.AsNoTracking().Where(x => x.CreatedAt >= from && x.CreatedAt < to);
        if (q.DepartmentId != null) j = j.Where(x => x.DepartmentId == q.DepartmentId);
        var data = await j.OrderByDescending(x => x.CreatedAt).Take(MaxRows).Select(x => new
        {
            x.Id, x.Title, Dept = x.Department!.Name, x.Status, x.Openings, x.PublishedAt, x.ApplicationDeadline,
            Apps = x.Applications.Count, Shortlisted = x.Applications.Count(a => a.Stage >= ApplicationStage.Shortlisted && a.Stage <= ApplicationStage.Hired),
            Hired = x.Applications.Count(a => a.Stage == ApplicationStage.Hired)
        }).ToListAsync(ct);
        var rows = data.Select(x => (IReadOnlyList<string>)
        [
            x.Id.ToString(), x.Title, x.Dept, x.Status.ToString(), x.Openings.ToString(), D(x.PublishedAt), D(x.ApplicationDeadline),
            x.Apps.ToString(), x.Shortlisted.ToString(), x.Hired.ToString()
        ]).ToList();
        return ("Vacancies", ["#", "Job", "Department", "Status", "Openings", "Published", "Deadline", "Applications", "Shortlisted+", "Hired"], rows,
        [
            new("Vacancies", data.Count), new("Openings", data.Sum(x => x.Openings)), new("Applications", data.Sum(x => x.Apps)),
            new("Hired", data.Sum(x => x.Hired))
        ]);
    }

    // ------------------------------------------------------------ exporters

    public static byte[] ToExcel(ReportDto r)
    {
        using var wb = new XLWorkbook();
        var ws = wb.Worksheets.Add(r.Title.Length > 31 ? r.Title[..31] : r.Title);
        ws.Cell(1, 1).Value = r.Title;
        ws.Cell(1, 1).Style.Font.SetBold().Font.SetFontSize(16).Font.SetFontColor(XLColor.FromHtml("#0A1F44"));
        ws.Cell(2, 1).Value = r.Subtitle;
        ws.Cell(3, 1).Value = $"Generated {r.GeneratedAt:yyyy-MM-dd HH:mm} UTC by {r.GeneratedBy} · HR Hiring Management System";
        ws.Range(2, 1, 3, 1).Style.Font.SetFontColor(XLColor.FromHtml("#64748B"));

        var row = 5;
        foreach (var s in r.Summary)
        {
            ws.Cell(row, 1).Value = s.Label;
            ws.Cell(row, 2).Value = s.Value;
            row++;
        }
        if (r.Summary.Count > 0) ws.Range(5, 1, row - 1, 1).Style.Font.SetBold();
        row++;

        for (var c = 0; c < r.Columns.Count; c++) ws.Cell(row, c + 1).Value = r.Columns[c];
        var header = ws.Range(row, 1, row, r.Columns.Count);
        header.Style.Font.SetBold().Font.SetFontColor(XLColor.White).Fill.SetBackgroundColor(XLColor.FromHtml("#0A1F44"));
        var first = row + 1;
        foreach (var data in r.Rows)
        {
            row++;
            for (var c = 0; c < data.Count; c++)
            {
                // Prefix formula-like text so a cell can never be evaluated as a formula (CSV/Excel injection).
                var v = data[c];
                if (v.Length > 0 && "=+-@".Contains(v[0]) && !double.TryParse(v, NumberStyles.Any, CultureInfo.InvariantCulture, out _)) v = "'" + v;
                ws.Cell(row, c + 1).SetValue(v);
            }
        }
        if (r.Rows.Count > 0)
        {
            var table = ws.Range(first - 1, 1, row, r.Columns.Count);
            table.Style.Border.SetOutsideBorder(XLBorderStyleValues.Thin).Border.SetInsideBorder(XLBorderStyleValues.Hair);
            ws.SheetView.FreezeRows(first - 1);
        }
        ws.Columns().AdjustToContents(1, 60);
        using var ms = new MemoryStream();
        wb.SaveAs(ms);
        return ms.ToArray();
    }

    public static byte[] ToPdf(ReportDto r)
    {
        PdfFonts.EnsureConfigured();
        var doc = new Document();
        doc.Info.Title = r.Title;
        doc.Info.Author = "HR Hiring Management System";
        var normal = doc.Styles[StyleNames.Normal]!;
        normal.Font.Name = PdfFonts.Family;
        normal.Font.Size = 8;

        var section = doc.AddSection();
        section.PageSetup = doc.DefaultPageSetup.Clone();
        section.PageSetup.Orientation = r.Columns.Count > 6 ? Orientation.Landscape : Orientation.Portrait;
        section.PageSetup.TopMargin = Unit.FromCentimeter(1.5);
        section.PageSetup.BottomMargin = Unit.FromCentimeter(1.5);
        section.PageSetup.LeftMargin = Unit.FromCentimeter(1.2);
        section.PageSetup.RightMargin = Unit.FromCentimeter(1.2);

        var navy = Color.FromRgb(0x0A, 0x1F, 0x44);
        var slate = Color.FromRgb(0x64, 0x74, 0x8B);
        var mist = Color.FromRgb(0xF4, 0xF7, 0xFB);

        var brand = section.AddParagraph("HR HIRING MANAGEMENT SYSTEM");
        brand.Format.Font.Size = 8;
        brand.Format.Font.Bold = true;
        brand.Format.Font.Color = Color.FromRgb(0x1E, 0x6B, 0xFF);
        var title = section.AddParagraph(r.Title);
        title.Format.Font.Size = 16;
        title.Format.Font.Bold = true;
        title.Format.Font.Color = navy;
        var sub = section.AddParagraph($"{r.Subtitle}\nGenerated {r.GeneratedAt:yyyy-MM-dd HH:mm} UTC by {r.GeneratedBy}");
        sub.Format.Font.Color = slate;
        sub.Format.SpaceAfter = Unit.FromPoint(8);

        if (r.Summary.Count > 0)
        {
            var sp = section.AddParagraph(string.Join("    ", r.Summary.Select(s => $"{s.Label}: {s.Value.ToString("0.##", CultureInfo.InvariantCulture)}")));
            sp.Format.Font.Bold = true;
            sp.Format.SpaceAfter = Unit.FromPoint(8);
        }

        var pageWidth = (section.PageSetup.Orientation == Orientation.Landscape ? 29.7 : 21.0) - 2.4;
        var table = section.AddTable();
        table.Borders.Width = 0.25;
        table.Borders.Color = Color.FromRgb(0xE2, 0xE8, 0xF0);
        var colWidth = Unit.FromCentimeter(pageWidth / Math.Max(1, r.Columns.Count));
        foreach (var _ in r.Columns) table.AddColumn(colWidth);
        var head = table.AddRow();
        head.HeadingFormat = true;
        head.Shading.Color = navy;
        head.Format.Font.Color = Colors.White;
        head.Format.Font.Bold = true;
        for (var c = 0; c < r.Columns.Count; c++) head.Cells[c].AddParagraph(r.Columns[c]);
        var i = 0;
        foreach (var data in r.Rows)
        {
            var tr = table.AddRow();
            if (i++ % 2 == 1) tr.Shading.Color = mist;
            for (var c = 0; c < data.Count && c < r.Columns.Count; c++) tr.Cells[c].AddParagraph(data[c]);
        }
        if (r.Rows.Count == 0) section.AddParagraph("No records match these filters.").Format.Font.Color = slate;

        var footer = section.Footers.Primary.AddParagraph();
        footer.AddText("Confidential · Page ");
        footer.AddPageField();
        footer.AddText(" of ");
        footer.AddNumPagesField();
        footer.Format.Font.Color = slate;
        footer.Format.Alignment = ParagraphAlignment.Right;

        var renderer = new PdfDocumentRenderer { Document = doc };
        renderer.RenderDocument();
        using var ms = new MemoryStream();
        renderer.PdfDocument.Save(ms, false);
        return ms.ToArray();
    }
}

/// <summary>
/// PDFsharp 6 needs an explicit font source. We look for a regular/bold sans-serif TTF pair in the
/// usual OS font folders (Windows: Arial / Segoe UI; Linux: DejaVu / Liberation) and fail with a clear
/// message if none is installed.
/// </summary>
public sealed class PdfFonts : IFontResolver
{
    public const string Family = "ReportSans";
    private static readonly object Gate = new();
    private static bool _configured;
    private readonly string _regular;
    private readonly string _bold;

    private PdfFonts(string regular, string bold) { _regular = regular; _bold = bold; }

    public static void EnsureConfigured()
    {
        if (_configured) return;
        lock (Gate)
        {
            if (_configured) return;
            if (GlobalFontSettings.FontResolver == null)
            {
                var pair = FindFonts() ?? throw new InvalidOperationException(
                    "No TrueType font was found for PDF export. Install Arial, DejaVu Sans or Liberation Sans on the server.");
                GlobalFontSettings.FontResolver = new PdfFonts(pair.Regular, pair.Bold);
            }
            _configured = true;
        }
    }

    private static (string Regular, string Bold)? FindFonts()
    {
        var dirs = new List<string> { Environment.GetFolderPath(Environment.SpecialFolder.Fonts), "/usr/share/fonts", "/usr/local/share/fonts", "/Library/Fonts", "/System/Library/Fonts/Supplemental" };
        var candidates = new (string R, string B)[]
        {
            ("arial.ttf", "arialbd.ttf"), ("segoeui.ttf", "segoeuib.ttf"), ("DejaVuSans.ttf", "DejaVuSans-Bold.ttf"),
            ("LiberationSans-Regular.ttf", "LiberationSans-Bold.ttf"), ("Arial.ttf", "Arial Bold.ttf")
        };
        foreach (var dir in dirs.Where(d => !string.IsNullOrEmpty(d) && Directory.Exists(d)))
        {
            foreach (var (r, b) in candidates)
            {
                var reg = Directory.EnumerateFiles(dir, r, SearchOption.AllDirectories).FirstOrDefault();
                if (reg == null) continue;
                var bold = Directory.EnumerateFiles(dir, b, SearchOption.AllDirectories).FirstOrDefault() ?? reg;
                return (reg, bold);
            }
        }
        return null;
    }

    public FontResolverInfo? ResolveTypeface(string familyName, bool bold, bool italic) =>
        new(bold ? "rs-bold" : "rs-regular");

    public byte[]? GetFont(string faceName) => File.ReadAllBytes(faceName == "rs-bold" ? _bold : _regular);
}
