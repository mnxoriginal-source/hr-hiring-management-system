using System.Security.Cryptography;
using System.Text.Json;
using System.Text.RegularExpressions;
using DocumentFormat.OpenXml.Packaging;
using HRHiringSystemAPI.Data;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Helper;
using HRHiringSystemAPI.Models;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace HRHiringSystemAPI.Services;

/// <summary>Private file storage outside any web-served folder. File names are server-generated GUIDs.</summary>
public interface IFileStorage
{
    Task SaveAsync(string name, byte[] content, CancellationToken ct);
    Stream OpenRead(string name);
    void Delete(string name);
}

public class LocalFileStorage : IFileStorage
{
    private static readonly Regex SafeName = new(@"^[a-f0-9]{32}\.(pdf|docx)$", RegexOptions.Compiled);
    private readonly string _root;

    public LocalFileStorage(IOptions<StorageOptions> options, IHostEnvironment env)
    {
        var root = options.Value.Root;
        _root = Path.GetFullPath(Path.IsPathRooted(root) ? root : Path.Combine(env.ContentRootPath, root));
        Directory.CreateDirectory(_root);
    }

    private string PathFor(string name)
    {
        // Only names we generated are accepted: no path traversal is possible.
        if (!SafeName.IsMatch(name)) throw new InvalidOperationException("Invalid storage name.");
        return Path.Combine(_root, name);
    }

    public async Task SaveAsync(string name, byte[] content, CancellationToken ct) =>
        await File.WriteAllBytesAsync(PathFor(name), content, ct);

    public Stream OpenRead(string name)
    {
        var path = PathFor(name);
        if (!File.Exists(path)) throw ApiException.NotFound("File");
        return new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read);
    }

    public void Delete(string name)
    {
        var path = PathFor(name);
        if (File.Exists(path)) File.Delete(path);
    }
}

public class CandidateService(
    AppDbContext db,
    UserManager<AppUser> users,
    ICurrentUser current,
    IAuditService audit,
    IFileStorage storage,
    TokenService tokens,
    IOptions<StorageOptions> storageOptions)
{
    public static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web)
    {
        Converters = { new System.Text.Json.Serialization.JsonStringEnumConverter() }
    };

    private const int MaxActiveCvs = 10;

    // ------------------------------------------------------------ profile

    public async Task<CandidateProfileDto> GetProfileAsync(int candidateId, CancellationToken ct)
    {
        var user = await db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == candidateId, ct) ?? throw ApiException.NotFound("Candidate");
        var p = await db.CandidateProfiles.AsNoTracking()
                    .Include(x => x.Skills).Include(x => x.Educations).Include(x => x.Experiences)
                    .Include(x => x.Certifications).Include(x => x.Languages).AsSplitQuery()
                    .FirstOrDefaultAsync(x => x.UserId == candidateId, ct)
                ?? throw ApiException.NotFound("Candidate profile");
        var cv = await db.CvDocuments.AsNoTracking().Where(c => c.CandidateId == candidateId && c.IsCurrent && !c.IsDeleted)
            .Select(c => ToDto(c)).FirstOrDefaultAsync(ct);

        var (percent, missing) = Completion(p, user, cv != null);
        return new CandidateProfileDto(user.Id, user.FullName, user.Email ?? "", p.Phone, p.Address, p.City, p.Country,
            p.Headline, p.Summary, p.LinkedInUrl, p.PortfolioUrl,
            p.Skills.OrderBy(s => s.Name).Select(s => s.Name).ToList(),
            p.Educations.OrderByDescending(e => e.EndYear ?? 9999).Select(e => new EducationItem
            { Institution = e.Institution, Degree = e.Degree, FieldOfStudy = e.FieldOfStudy, Level = e.Level, StartYear = e.StartYear, EndYear = e.EndYear }).ToList(),
            p.Experiences.OrderByDescending(e => e.IsCurrent).ThenByDescending(e => e.StartDate).Select(e => new ExperienceItem
            { Company = e.Company, Title = e.Title, StartDate = e.StartDate, EndDate = e.EndDate, IsCurrent = e.IsCurrent, Description = e.Description }).ToList(),
            p.Certifications.Select(c => new CertificationItem { Name = c.Name, Issuer = c.Issuer, Year = c.Year }).ToList(),
            p.Languages.Select(l => new LanguageItem { Name = l.Name, Proficiency = l.Proficiency }).ToList(),
            cv, percent, missing);
    }

    /// <summary>HR may only open profiles of candidates who applied to a vacancy.</summary>
    public async Task<CandidateProfileDto> GetForStaffAsync(int candidateId, CancellationToken ct)
    {
        if (!await db.Applications.AnyAsync(a => a.CandidateId == candidateId, ct)) throw ApiException.NotFound("Candidate");
        audit.Log("candidate.profile_viewed", nameof(AppUser), candidateId);
        await db.SaveChangesAsync(ct);
        return await GetProfileAsync(candidateId, ct);
    }

    public async Task<CandidateProfileDto> UpdateProfileAsync(UpdateProfileRequest req, CancellationToken ct)
    {
        var me = current.Id;
        var user = await db.Users.FirstAsync(u => u.Id == me, ct);
        var p = await db.CandidateProfiles
                    .Include(x => x.Skills).Include(x => x.Educations).Include(x => x.Experiences)
                    .Include(x => x.Certifications).Include(x => x.Languages).AsSplitQuery()
                    .FirstOrDefaultAsync(x => x.UserId == me, ct) ?? throw ApiException.NotFound("Candidate profile");

        foreach (var e in req.Educations)
            if (e.StartYear != null && e.EndYear != null && e.EndYear < e.StartYear)
                throw ApiException.Validation("educations", "Education end year cannot be before the start year.");
        foreach (var e in req.Experiences)
            if (e.StartDate != null && e.EndDate != null && e.EndDate < e.StartDate)
                throw ApiException.Validation("experiences", "Experience end date cannot be before the start date.");

        user.FullName = req.FullName.Trim();
        user.PhoneNumber = req.Phone.TrimToNull();
        p.Phone = req.Phone.TrimToNull();
        p.Address = req.Address.TrimToNull();
        p.City = req.City.TrimToNull();
        p.Country = req.Country.TrimToNull();
        p.Headline = req.Headline.TrimToNull();
        p.Summary = req.Summary.TrimToNull();
        p.LinkedInUrl = SafeUrl(req.LinkedInUrl, "linkedInUrl");
        p.PortfolioUrl = SafeUrl(req.PortfolioUrl, "portfolioUrl");
        p.UpdatedAt = DateTime.UtcNow;

        db.RemoveRange(p.Skills); p.Skills.Clear();
        db.RemoveRange(p.Educations); p.Educations.Clear();
        db.RemoveRange(p.Experiences); p.Experiences.Clear();
        db.RemoveRange(p.Certifications); p.Certifications.Clear();
        db.RemoveRange(p.Languages); p.Languages.Clear();

        foreach (var s in req.Skills.CleanNames(60)) p.Skills.Add(new CandidateSkill { Name = s });
        foreach (var e in req.Educations)
            p.Educations.Add(new CandidateEducation { Institution = e.Institution.Trim(), Degree = e.Degree.Trim(), FieldOfStudy = e.FieldOfStudy.TrimToNull(), Level = e.Level, StartYear = e.StartYear, EndYear = e.EndYear });
        foreach (var e in req.Experiences)
            p.Experiences.Add(new CandidateExperience { Company = e.Company.Trim(), Title = e.Title.Trim(), StartDate = e.StartDate, EndDate = e.IsCurrent ? null : e.EndDate, IsCurrent = e.IsCurrent, Description = e.Description.TrimToNull() });
        foreach (var c in req.Certifications)
            p.Certifications.Add(new CandidateCertification { Name = c.Name.Trim(), Issuer = c.Issuer.TrimToNull(), Year = c.Year });
        foreach (var l in req.Languages.DistinctBy(l => l.Name.Trim().ToLowerInvariant()))
            p.Languages.Add(new CandidateLanguage { Name = l.Name.Trim(), Proficiency = l.Proficiency.TrimToNull() });

        audit.Log("candidate.profile_updated", nameof(CandidateProfile), me);
        await db.SaveChangesAsync(ct);
        return await GetProfileAsync(me, ct);
    }

    public static (int Percent, List<string> Missing) Completion(CandidateProfile p, AppUser user, bool hasCv)
    {
        var missing = new List<string>();
        var score = 0;
        void Check(bool ok, int weight, string label) { if (ok) score += weight; else missing.Add(label); }
        Check(!string.IsNullOrWhiteSpace(user.FullName) && !string.IsNullOrWhiteSpace(p.Phone), 10, "Phone number");
        Check(!string.IsNullOrWhiteSpace(p.Headline), 10, "Professional headline");
        Check(!string.IsNullOrWhiteSpace(p.Summary), 10, "Professional summary");
        Check(p.Skills.Count >= 3, 15, "At least 3 skills");
        Check(p.Educations.Count > 0, 15, "Education");
        Check(p.Experiences.Count > 0, 15, "Work experience");
        Check(hasCv, 20, "CV upload");
        Check(p.Languages.Count > 0 || !string.IsNullOrWhiteSpace(p.LinkedInUrl) || !string.IsNullOrWhiteSpace(p.PortfolioUrl), 5, "Languages or links");
        return (score, missing);
    }

    private static string? SafeUrl(string? url, string field)
    {
        var u = url.TrimToNull();
        if (u == null) return null;
        if (!Uri.TryCreate(u, UriKind.Absolute, out var uri) || (uri.Scheme != Uri.UriSchemeHttps && uri.Scheme != Uri.UriSchemeHttp))
            throw ApiException.Validation(field, "Enter a valid http(s) link.");
        return uri.ToString();
    }

    // ------------------------------------------------------------ CVs

    public static CvDocumentDto ToDto(CvDocument c) =>
        new(c.Id, c.OriginalFileName, c.SizeBytes, c.ContentType, c.UploadedAt, c.IsCurrent, c.ParseStatus, c.ParseError);

    public async Task<List<CvDocumentDto>> MyCvsAsync(CancellationToken ct)
    {
        var me = current.Id;
        return await db.CvDocuments.AsNoTracking().Where(c => c.CandidateId == me && !c.IsDeleted)
            .OrderByDescending(c => c.UploadedAt).Select(c => ToDto(c)).ToListAsync(ct);
    }

    public async Task<CvDocumentDto> UploadCvAsync(IFormFile? file, CancellationToken ct)
    {
        var me = current.Id;
        if (file == null || file.Length == 0) throw ApiException.Validation("file", "Choose a CV file to upload.");
        var max = storageOptions.Value.MaxCvBytes;
        if (file.Length > max)
            throw new ApiException(413, "file_too_large", $"The file is too large. The maximum size is {max / (1024 * 1024)} MB.");

        var extension = Path.GetExtension(file.FileName ?? "").ToLowerInvariant();
        if (extension is not (".pdf" or ".docx"))
            throw ApiException.BadRequest("Only PDF and DOCX files are accepted.", "unsupported_file_type");

        byte[] bytes;
        using (var ms = new MemoryStream())
        {
            await file.CopyToAsync(ms, ct);
            bytes = ms.ToArray();
        }
        if (bytes.Length > max)
            throw new ApiException(413, "file_too_large", $"The file is too large. The maximum size is {max / (1024 * 1024)} MB.");
        // Content checks: the extension must match the real file signature.
        if (!IsValidContent(bytes, extension))
            throw ApiException.BadRequest("The file content does not match a valid PDF or DOCX document.", "invalid_file_content");

        if (await db.CvDocuments.CountAsync(c => c.CandidateId == me && !c.IsDeleted, ct) >= MaxActiveCvs)
            throw ApiException.Conflict($"You can keep up to {MaxActiveCvs} CVs. Delete an old one first.", "too_many_cvs");

        var doc = new CvDocument
        {
            CandidateId = me,
            OriginalFileName = SanitizeFileName(file.FileName ?? "cv" + extension, extension),
            StoredFileName = Guid.NewGuid().ToString("N") + extension,
            ContentType = extension == ".pdf" ? "application/pdf" : "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
            SizeBytes = bytes.Length,
            Sha256 = Convert.ToHexString(SHA256.HashData(bytes)).ToLowerInvariant()
        };
        ParseInto(doc, bytes, extension);

        await storage.SaveAsync(doc.StoredFileName, bytes, ct);
        try
        {
            await db.CvDocuments.Where(c => c.CandidateId == me && c.IsCurrent)
                .ExecuteUpdateAsync(s => s.SetProperty(c => c.IsCurrent, false), ct);
            db.CvDocuments.Add(doc);
            audit.Log("cv.uploaded", nameof(CvDocument), null, $"size={doc.SizeBytes}; parse={doc.ParseStatus}");
            await db.SaveChangesAsync(ct);
        }
        catch
        {
            storage.Delete(doc.StoredFileName); // keep storage and database consistent
            throw;
        }
        return ToDto(doc);
    }

    public static void ParseInto(CvDocument doc, byte[] bytes, string extension)
    {
        try
        {
            var text = CvTextExtractor.Extract(bytes, extension);
            if (text.Count(char.IsLetter) < 30)
            {
                doc.ParseStatus = CvParseStatus.Failed;
                doc.ParseError = "No readable text was found (the CV may be a scanned image). HR can still open the original file.";
                return;
            }
            doc.ExtractedText = text;
            doc.ParsedDataJson = JsonSerializer.Serialize(CvParser.Parse(text), Json);
            doc.ParseStatus = CvParseStatus.Parsed;
        }
        catch (Exception)
        {
            doc.ParseStatus = CvParseStatus.Failed;
            doc.ParseError = "The document could not be read. It may be corrupted or password-protected.";
        }
    }

    public async Task SetCurrentCvAsync(int id, CancellationToken ct)
    {
        var me = current.Id;
        var doc = await db.CvDocuments.FirstOrDefaultAsync(c => c.Id == id && c.CandidateId == me && !c.IsDeleted, ct)
                  ?? throw ApiException.NotFound("CV");
        await db.CvDocuments.Where(c => c.CandidateId == me && c.IsCurrent).ExecuteUpdateAsync(s => s.SetProperty(c => c.IsCurrent, false), ct);
        doc.IsCurrent = true;
        await db.SaveChangesAsync(ct);
    }

    public async Task DeleteCvAsync(int id, CancellationToken ct)
    {
        var me = current.Id;
        var doc = await db.CvDocuments.FirstOrDefaultAsync(c => c.Id == id && c.CandidateId == me && !c.IsDeleted, ct)
                  ?? throw ApiException.NotFound("CV");
        var inActiveUse = await db.Applications.AnyAsync(a => a.CvDocumentId == id &&
            a.Stage != ApplicationStage.Hired && a.Stage != ApplicationStage.Rejected && a.Stage != ApplicationStage.Withdrawn, ct);
        if (inActiveUse)
            throw ApiException.Conflict("This CV is attached to an active application and cannot be deleted.", "cv_in_use");
        SecureErase(doc);
        audit.Log("cv.deleted", nameof(CvDocument), id);
        await db.SaveChangesAsync(ct);
    }

    private void SecureErase(CvDocument doc)
    {
        storage.Delete(doc.StoredFileName);
        doc.IsDeleted = true;
        doc.IsCurrent = false;
        doc.ExtractedText = null;
        doc.ParsedDataJson = null;
        doc.OriginalFileName = "deleted" + Path.GetExtension(doc.StoredFileName);
    }

    /// <summary>Owner candidate or HR/Admin. Returns the stream of the original file.</summary>
    public async Task<(Stream Stream, string ContentType, string FileName)> OpenCvAsync(int id, CancellationToken ct)
    {
        var doc = await db.CvDocuments.AsNoTracking().FirstOrDefaultAsync(c => c.Id == id && !c.IsDeleted, ct)
                  ?? throw ApiException.NotFound("CV");
        if (current.IsCandidate && doc.CandidateId != current.Id) throw ApiException.NotFound("CV");
        if (!current.IsCandidate && !current.IsHr && !current.IsAdmin) throw ApiException.Forbidden();
        if (!current.IsCandidate)
        {
            audit.Log("cv.downloaded", nameof(CvDocument), id, $"candidate={doc.CandidateId}");
            await db.SaveChangesAsync(ct);
        }
        return (storage.OpenRead(doc.StoredFileName), doc.ContentType, doc.OriginalFileName);
    }

    public async Task<CvDetailsDto> CvDetailsAsync(int id, CancellationToken ct)
    {
        var doc = await db.CvDocuments.AsNoTracking().FirstOrDefaultAsync(c => c.Id == id && !c.IsDeleted, ct)
                  ?? throw ApiException.NotFound("CV");
        if (current.IsCandidate && doc.CandidateId != current.Id) throw ApiException.NotFound("CV");
        string? correctedBy = doc.ParsedCorrectedById == null ? null
            : await db.Users.Where(u => u.Id == doc.ParsedCorrectedById).Select(u => u.FullName).FirstOrDefaultAsync(ct);
        var parsed = doc.ParsedDataJson == null ? null : JsonSerializer.Deserialize<CvParsedData>(doc.ParsedDataJson, Json);
        var preview = doc.ExtractedText is { Length: > 3000 } t ? t[..3000] : doc.ExtractedText;
        return new CvDetailsDto(ToDto(doc), parsed, correctedBy, doc.ParsedCorrectedAt, preview);
    }

    /// <summary>HR correction of extracted data (screening uses the corrected values).</summary>
    public async Task<CvDetailsDto> CorrectParsedDataAsync(int id, CvParsedData data, CancellationToken ct)
    {
        var doc = await db.CvDocuments.FirstOrDefaultAsync(c => c.Id == id && !c.IsDeleted, ct) ?? throw ApiException.NotFound("CV");
        data.Skills = data.Skills.CleanNames(60);
        data.Certifications = data.Certifications.CleanNames(30);
        data.Languages = data.Languages.CleanNames(20);
        doc.ParsedDataJson = JsonSerializer.Serialize(data, Json);
        doc.ParseStatus = CvParseStatus.Parsed;
        doc.ParseError = null;
        doc.ParsedCorrectedById = current.Id;
        doc.ParsedCorrectedAt = DateTime.UtcNow;
        audit.Log("cv.parsed_data_corrected", nameof(CvDocument), id);
        await db.SaveChangesAsync(ct);
        return await CvDetailsAsync(id, ct);
    }

    // ------------------------------------------------------------ account deletion (data protection)

    /// <summary>
    /// Deletes the candidate's personal data: CV files are erased, the profile is cleared, the account is
    /// anonymized and deactivated, open applications are withdrawn. Anonymous application records remain
    /// for recruitment statistics.
    /// </summary>
    public async Task DeleteMyAccountAsync(string password, CancellationToken ct)
    {
        var me = current.Id;
        var user = await users.FindByIdAsync(me.ToString()) ?? throw ApiException.NotFound("User");
        if (!await users.CheckPasswordAsync(user, password))
            throw ApiException.Validation("password", "The password is incorrect.");

        await using var tx = await db.Database.BeginTransactionAsync(ct);
        var open = await db.Applications.Where(a => a.CandidateId == me &&
            a.Stage != ApplicationStage.Hired && a.Stage != ApplicationStage.Rejected && a.Stage != ApplicationStage.Withdrawn).ToListAsync(ct);
        foreach (var a in open)
        {
            db.ApplicationStageHistory.Add(new ApplicationStageHistory
            { ApplicationId = a.Id, FromStage = a.Stage, ToStage = ApplicationStage.Withdrawn, ChangedById = me, Reason = "Account deleted by candidate" });
            a.Stage = ApplicationStage.Withdrawn;
            a.StageChangedAt = DateTime.UtcNow;
            a.CoverLetter = null;
        }
        foreach (var doc in await db.CvDocuments.Where(c => c.CandidateId == me && !c.IsDeleted).ToListAsync(ct))
            SecureErase(doc);

        var profile = await db.CandidateProfiles.Include(x => x.Skills).Include(x => x.Educations).Include(x => x.Experiences)
            .Include(x => x.Certifications).Include(x => x.Languages).FirstAsync(x => x.UserId == me, ct);
        db.RemoveRange(profile.Skills); db.RemoveRange(profile.Educations); db.RemoveRange(profile.Experiences);
        db.RemoveRange(profile.Certifications); db.RemoveRange(profile.Languages);
        profile.Phone = profile.Address = profile.City = profile.Country = profile.Headline = profile.Summary = null;
        profile.LinkedInUrl = profile.PortfolioUrl = null;

        await db.SavedJobs.Where(s => s.CandidateId == me).ExecuteDeleteAsync(ct);
        await db.Notifications.Where(n => n.RecipientId == me).ExecuteDeleteAsync(ct);

        var anon = $"deleted-{me}-{Guid.NewGuid():N}@deleted.invalid";
        user.FullName = "Deleted candidate";
        user.Email = anon; user.NormalizedEmail = anon.ToUpperInvariant();
        user.UserName = anon; user.NormalizedUserName = anon.ToUpperInvariant();
        user.PhoneNumber = null;
        user.IsActive = false;
        user.IsDeleted = true;
        user.PasswordHash = null;
        await users.UpdateAsync(user);
        await users.UpdateSecurityStampAsync(user);
        await tokens.RevokeAllAsync(me, ct);

        audit.Log("candidate.account_deleted", nameof(AppUser), me, userEmail: anon);
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
    }

    // ------------------------------------------------------------ helpers

    public static bool IsValidContent(byte[] bytes, string extension)
    {
        if (extension == ".pdf")
            return bytes.Length > 5 && bytes[0] == '%' && bytes[1] == 'P' && bytes[2] == 'D' && bytes[3] == 'F' && bytes[4] == '-';
        if (bytes.Length < 4 || bytes[0] != 'P' || bytes[1] != 'K' || bytes[2] != 3 || bytes[3] != 4) return false;
        try
        {
            using var ms = new MemoryStream(bytes, writable: false);
            using var doc = WordprocessingDocument.Open(ms, false);
            // Macro-enabled documents are rejected even if renamed to .docx.
            return doc.MainDocumentPart != null && doc.MainDocumentPart.VbaProjectPart == null
                   && doc.DocumentType == DocumentFormat.OpenXml.WordprocessingDocumentType.Document;
        }
        catch { return false; }
    }

    public static string SanitizeFileName(string name, string extension)
    {
        var baseName = Path.GetFileNameWithoutExtension(Path.GetFileName(name));
        baseName = Regex.Replace(baseName, @"[^\w\-. ]", "_").Trim(' ', '.');
        if (baseName.Length == 0) baseName = "cv";
        if (baseName.Length > 100) baseName = baseName[..100];
        return baseName + extension;
    }
}
