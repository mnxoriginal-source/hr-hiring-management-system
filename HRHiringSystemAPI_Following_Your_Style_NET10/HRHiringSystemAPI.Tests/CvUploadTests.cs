using System.Net;
using System.Text;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Models;
using HRHiringSystemAPI.Services;
using HRHiringSystemAPI.Tests.Infrastructure;
using Xunit;

namespace HRHiringSystemAPI.Tests;

[Collection(ApiCollection.Name)]
public class CvUploadTests(ApiFactory api)
{
    [Fact]
    public async Task Pdf_cv_is_accepted_and_parsed()
    {
        var (c, _) = await api.RegisterCandidateAsync("Pdf Uploader");
        var r = await c.Http.PostAsync("/api/candidates/me/cvs", TestDocuments.Form(TestDocuments.Pdf(), "cv.pdf", TestDocuments.PdfType));
        var cv = await ApiClient.Read<CvDocumentDto>(r);
        Assert.Equal(CvParseStatus.Parsed, cv.ParseStatus);
        var details = await c.GetAsync<CvDetailsDto>($"/api/cvs/{cv.Id}");
        var json = System.Text.Json.JsonSerializer.Serialize(details, ApiFactory.Json);
        Assert.Contains("C#", json);
    }

    [Fact]
    public async Task Executable_renamed_to_pdf_is_rejected()
    {
        var (c, _) = await api.RegisterCandidateAsync("Bad Uploader");
        var fake = Encoding.ASCII.GetBytes("MZ\u0090\0 this is not a pdf");
        var r = await c.Http.PostAsync("/api/candidates/me/cvs", TestDocuments.Form(fake, "cv.pdf", TestDocuments.PdfType));
        Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
    }

    [Fact]
    public async Task Unsupported_extension_is_rejected()
    {
        var (c, _) = await api.RegisterCandidateAsync("Exe Uploader");
        var r = await c.Http.PostAsync("/api/candidates/me/cvs", TestDocuments.Form(TestDocuments.Pdf(), "cv.exe", "application/octet-stream"));
        Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
    }

    [Fact]
    public async Task Oversized_file_is_rejected()
    {
        var (c, _) = await api.RegisterCandidateAsync("Big Uploader");
        var big = new byte[5 * 1024 * 1024 + 10];
        Encoding.ASCII.GetBytes("%PDF-1.7\n").CopyTo(big, 0);
        var r = await c.Http.PostAsync("/api/candidates/me/cvs", TestDocuments.Form(big, "cv.pdf", TestDocuments.PdfType));
        Assert.Equal(HttpStatusCode.RequestEntityTooLarge, r.StatusCode);
    }

    [Fact]
    public async Task Hr_cannot_upload_a_cv_as_a_candidate()
    {
        var (hr, _) = await api.CreateHrAsync("Hr Uploader");
        var r = await hr.Http.PostAsync("/api/candidates/me/cvs", TestDocuments.Form(TestDocuments.Docx(), "cv.docx", TestDocuments.DocxType));
        Assert.Equal(HttpStatusCode.Forbidden, r.StatusCode);
    }

    [Fact]
    public async Task Cv_used_by_an_active_application_cannot_be_deleted()
    {
        var s = await Scenario.CreateAsync(api);
        var job = await s.PublishedJobAsync("Cloud Engineer");
        var (c, _) = await api.RegisterCandidateAsync("Cv Keeper");
        var cv = await Scenario.UploadCvAsync(c);
        await c.PostAsync<MyApplicationDto>("/api/applications", new ApplyRequest { JobId = job.Id });
        var del = await c.Http.DeleteAsync($"/api/candidates/me/cvs/{cv.Id}");
        Assert.Equal(HttpStatusCode.Conflict, del.StatusCode);
    }

    [Fact]
    public async Task Candidate_account_deletion_anonymizes_data_and_blocks_sign_in()
    {
        var (c, auth) = await api.RegisterCandidateAsync("Leaving Candidate");
        await Scenario.UploadCvAsync(c);
        await c.ExpectStatusAsync(HttpStatusCode.BadRequest, c.PostRawAsync("/api/candidates/me/delete", new DeleteAccountRequest { Password = "WrongPass1" }));
        await c.ExpectStatusAsync(HttpStatusCode.NoContent, c.PostRawAsync("/api/candidates/me/delete", new DeleteAccountRequest { Password = c.Password! }));
        Assert.Equal(HttpStatusCode.Unauthorized, (await c.GetRawAsync("/api/auth/me")).StatusCode);
        var login = await api.Anonymous().PostRawAsync("/api/auth/login", new LoginRequest { Email = c.Email!, Password = c.Password! });
        Assert.Equal(HttpStatusCode.Unauthorized, login.StatusCode);
        var stored = api.WithDb(db => db.Users.Single(u => u.Id == auth.User.Id));
        Assert.True(stored.IsDeleted);
        Assert.NotEqual(c.Email, stored.Email);
        Assert.False(api.WithDb(db => db.CvDocuments.Any(d => d.CandidateId == auth.User.Id && !d.IsDeleted)));
    }
}

/// <summary>Pure unit tests of the explainable screening engine and the CV parser (no database).</summary>
public class ScreeningEngineTests
{
    private static ScreeningInput Input(IEnumerable<string> skills, double years, EducationLevel edu, IEnumerable<string>? certs = null) => new(
        JobSkills: [new SkillDto("C#", true), new SkillDto("SQL Server", true), new SkillDto("Docker", false)],
        MinExperienceYears: 3, RequiredEducation: EducationLevel.Bachelor, RequiredCertifications: ["Azure Developer Associate"],
        Cv: new CvParsedData { Skills = [.. skills], YearsOfExperience = years, HighestEducation = edu, Certifications = [.. certs ?? []] },
        CvText: "", ProfileSkills: [], ProfileYears: null, ProfileEducation: null, ProfileCertifications: [],
        Weights: new ScreeningWeightsDto(50, 25, 15, 10));

    [Fact]
    public void Perfect_match_scores_high_and_explains_every_criterion()
    {
        var r = new RuleBasedScreeningEngine().Evaluate(Input(["C#", "SQL Server", "Docker"], 6, EducationLevel.Master, ["Azure Developer Associate"]));
        Assert.True(r.Overall >= 95, $"overall {r.Overall}");
        Assert.Empty(r.Missing);
        Assert.All(r.Criteria, c => Assert.False(string.IsNullOrWhiteSpace(c.Explanation)));
    }

    [Fact]
    public void Missing_skills_lower_the_score_and_are_listed()
    {
        var r = new RuleBasedScreeningEngine().Evaluate(Input(["C#"], 1, EducationLevel.Diploma));
        Assert.Contains("SQL Server", r.Missing);
        Assert.True(r.Overall < 60, $"overall {r.Overall}");
        Assert.InRange(r.Overall, 0, 100);
    }

    [Fact]
    public void Parser_extracts_skills_years_and_education_from_text()
    {
        var parsed = CvParser.Parse(string.Join("\n", TestDocuments.SampleCv), new DateTime(2026, 12, 1));
        Assert.Contains("C#", parsed.Skills);
        Assert.Contains("sara.ahmed@example.com", parsed.Emails);
        Assert.Equal(EducationLevel.Bachelor, parsed.HighestEducation);
        Assert.True(parsed.YearsOfExperience >= 5, $"years {parsed.YearsOfExperience}");
    }
}
