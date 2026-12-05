using System.Text;
using System.Text.RegularExpressions;
using DocumentFormat.OpenXml.Packaging;
using DocumentFormat.OpenXml.Wordprocessing;
using HRHiringSystemAPI.DTO;
using HRHiringSystemAPI.Models;
using UglyToad.PdfPig;
using UglyToad.PdfPig.DocumentLayoutAnalysis.TextExtractor;

namespace HRHiringSystemAPI.Services;

/// <summary>Extracts plain text from PDF (PdfPig) and DOCX (Open XML SDK). Never executes content.</summary>
public static class CvTextExtractor
{
    public static string Extract(byte[] bytes, string extension)
    {
        var text = extension switch
        {
            ".pdf" => ExtractPdf(bytes),
            ".docx" => ExtractDocx(bytes),
            _ => throw new NotSupportedException(extension)
        };
        // Normalize whitespace and cap size (protects the database and the parser).
        text = Regex.Replace(text.Replace("\r", ""), "[ \t ]+", " ");
        text = Regex.Replace(text, "\n{3,}", "\n\n").Trim();
        return text.Length > 100_000 ? text[..100_000] : text;
    }

    private static string ExtractPdf(byte[] bytes)
    {
        using var pdf = PdfDocument.Open(bytes);
        var sb = new StringBuilder();
        foreach (var page in pdf.GetPages().Take(20))
            sb.AppendLine(ContentOrderTextExtractor.GetText(page));
        return sb.ToString();
    }

    private static string ExtractDocx(byte[] bytes)
    {
        using var ms = new MemoryStream(bytes, writable: false);
        using var doc = WordprocessingDocument.Open(ms, false);
        var body = doc.MainDocumentPart?.Document?.Body;
        if (body == null) return "";
        return string.Join("\n", body.Descendants<Paragraph>().Select(p => p.InnerText));
    }
}

/// <summary>Canonical skills, certifications and languages with aliases, for explainable matching.</summary>
public static class SkillCatalog
{
    private static readonly (string Name, string[] Aliases)[] Skills =
    [
        ("C#", ["c#", "csharp", "c sharp"]), (".NET", [".net", "dotnet", ".net core", ".net framework"]),
        ("ASP.NET Core", ["asp.net core", "asp.net", "aspnet core", "asp.net mvc", "web api"]),
        ("Entity Framework", ["entity framework", "ef core", "entity framework core"]),
        ("Java", ["java"]), ("Spring Boot", ["spring boot", "spring framework"]), ("Kotlin", ["kotlin"]),
        ("Python", ["python"]), ("Django", ["django"]), ("Flask", ["flask"]), ("FastAPI", ["fastapi"]),
        ("JavaScript", ["javascript", "ecmascript"]), ("TypeScript", ["typescript"]), ("Node.js", ["node.js", "nodejs", "node js"]),
        ("React", ["react", "react.js", "reactjs"]), ("Angular", ["angular"]), ("Vue.js", ["vue", "vue.js", "vuejs"]),
        ("HTML", ["html", "html5"]), ("CSS", ["css", "css3", "sass", "scss"]), ("Tailwind CSS", ["tailwind"]),
        ("Flutter", ["flutter"]), ("Dart", ["dart"]), ("Swift", ["swift"]), ("Objective-C", ["objective-c"]),
        ("Android", ["android"]), ("iOS", ["ios"]), ("React Native", ["react native"]),
        ("C++", ["c++", "cpp"]), ("Go", ["golang"]), ("Rust", ["rust"]), ("PHP", ["php"]), ("Laravel", ["laravel"]),
        ("Ruby", ["ruby", "ruby on rails", "rails"]), ("Scala", ["scala"]), ("MATLAB", ["matlab"]),
        ("SQL", ["sql", "t-sql", "tsql", "pl/sql"]), ("SQL Server", ["sql server", "mssql", "ms sql"]),
        ("MySQL", ["mysql"]), ("PostgreSQL", ["postgresql", "postgres"]), ("Oracle Database", ["oracle"]),
        ("MongoDB", ["mongodb", "mongo"]), ("Redis", ["redis"]), ("Elasticsearch", ["elasticsearch"]),
        ("Docker", ["docker"]), ("Kubernetes", ["kubernetes", "k8s"]), ("Azure", ["azure", "microsoft azure"]),
        ("AWS", ["aws", "amazon web services"]), ("Google Cloud", ["gcp", "google cloud"]), ("Terraform", ["terraform"]),
        ("Linux", ["linux", "unix"]), ("Git", ["git", "github", "gitlab"]), ("CI/CD", ["ci/cd", "continuous integration", "jenkins", "github actions", "azure devops"]),
        ("REST APIs", ["rest", "restful", "rest api", "rest apis"]), ("GraphQL", ["graphql"]), ("Microservices", ["microservices", "microservice"]),
        ("Unit Testing", ["unit testing", "xunit", "nunit", "junit", "pytest", "tdd"]), ("Agile", ["agile", "scrum", "kanban"]),
        ("Machine Learning", ["machine learning", "ml"]), ("Deep Learning", ["deep learning"]), ("Data Analysis", ["data analysis", "data analytics"]),
        ("Power BI", ["power bi", "powerbi"]), ("Tableau", ["tableau"]), ("Excel", ["excel", "microsoft excel", "ms excel"]),
        ("Pandas", ["pandas"]), ("TensorFlow", ["tensorflow"]), ("PyTorch", ["pytorch"]), ("Statistics", ["statistics", "statistical analysis"]),
        ("UI/UX Design", ["ui/ux", "ux design", "ui design", "user experience"]), ("Figma", ["figma"]), ("Adobe XD", ["adobe xd"]),
        ("Photoshop", ["photoshop"]), ("Illustrator", ["illustrator"]),
        ("Project Management", ["project management"]), ("Recruitment", ["recruitment", "recruiting", "talent acquisition"]),
        ("Onboarding", ["onboarding"]), ("Payroll", ["payroll"]), ("Employee Relations", ["employee relations"]),
        ("Performance Management", ["performance management"]), ("HRIS", ["hris", "hr information system"]),
        ("Accounting", ["accounting", "bookkeeping"]), ("Financial Analysis", ["financial analysis", "financial modeling", "financial modelling"]),
        ("Budgeting", ["budgeting", "forecasting"]), ("IFRS", ["ifrs"]), ("SAP", ["sap"]), ("ERP", ["erp"]),
        ("Sales", ["sales", "business development"]), ("Digital Marketing", ["digital marketing", "seo", "sem", "social media marketing"]),
        ("Content Writing", ["content writing", "copywriting"]), ("CRM", ["crm", "salesforce", "hubspot"]),
        ("Customer Service", ["customer service", "customer support"]), ("Negotiation", ["negotiation"]),
        ("Communication", ["communication skills", "communication"]), ("Leadership", ["leadership", "team leadership"]),
        ("Problem Solving", ["problem solving", "problem-solving"]), ("Teamwork", ["teamwork", "team player"]),
        ("Time Management", ["time management"]), ("Supply Chain", ["supply chain", "logistics"]),
        ("Networking", ["networking", "tcp/ip", "cisco"]), ("Cybersecurity", ["cybersecurity", "cyber security", "information security"]),
        ("OOP", ["oop", "object-oriented", "object oriented"]), ("Design Patterns", ["design patterns", "solid principles"]),
        ("Data Structures", ["data structures", "algorithms"])
    ];

    public static readonly string[] Certifications =
    [
        "PMP", "PRINCE2", "CAPM", "Scrum Master", "CSM", "PSM", "ITIL", "CCNA", "CCNP", "CISSP", "CEH", "CompTIA Security+",
        "CompTIA A+", "AWS Certified", "Azure Fundamentals", "Microsoft Certified", "Google Professional", "Oracle Certified",
        "CPA", "ACCA", "CMA", "CFA", "SHRM-CP", "SHRM-SCP", "PHR", "SPHR", "CIPD", "Six Sigma", "Lean Six Sigma", "TOEFL", "IELTS"
    ];

    public static readonly string[] Languages =
    [
        "Arabic", "English", "French", "German", "Spanish", "Italian", "Portuguese", "Russian", "Turkish", "Chinese",
        "Mandarin", "Japanese", "Korean", "Hindi", "Urdu", "Persian", "Dutch", "Swedish", "Greek", "Hebrew"
    ];

    private static readonly Dictionary<string, Regex> Matchers = Skills
        .SelectMany(s => s.Aliases.Select(a => (s.Name, Alias: a)))
        .GroupBy(x => x.Name)
        .ToDictionary(g => g.Key, g => new Regex(
            "(?<![A-Za-z0-9])(" + string.Join("|", g.Select(x => Regex.Escape(x.Alias))) + ")(?![A-Za-z0-9#+])",
            RegexOptions.IgnoreCase | RegexOptions.Compiled));

    public static IEnumerable<string> FindSkills(string text) =>
        Matchers.Where(m => m.Value.IsMatch(text)).Select(m => m.Key);

    /// <summary>Maps an alias ("csharp") to its canonical name ("C#"); unknown skills keep their own name.</summary>
    public static string Canonical(string skill)
    {
        var s = skill.Trim();
        foreach (var (name, aliases) in Skills)
            if (string.Equals(name, s, StringComparison.OrdinalIgnoreCase) || aliases.Any(a => string.Equals(a, s, StringComparison.OrdinalIgnoreCase)))
                return name;
        return s;
    }

    /// <summary>True when the text mentions the skill (catalog aliases or the literal name).</summary>
    public static bool TextMentions(string text, string skill)
    {
        var canonical = Canonical(skill);
        if (Matchers.TryGetValue(canonical, out var rx)) return rx.IsMatch(text);
        return Regex.IsMatch(text, "(?<![A-Za-z0-9])" + Regex.Escape(skill.Trim()) + "(?![A-Za-z0-9])", RegexOptions.IgnoreCase);
    }
}

/// <summary>
/// Transparent, rule-based CV parser. It only extracts job-relevant information
/// (skills, education level, experience, certifications, languages, projects, contact links).
/// It does not infer age, gender, nationality, religion or any other protected characteristic.
/// </summary>
public static class CvParser
{
    private enum Section { None, Education, Experience, Certifications, Languages, Projects, Skills, Other }

    private static readonly (Section Section, Regex Rx)[] Headings =
    [
        (Section.Education, new Regex(@"^(education|academic|academics|qualifications|education\s*&\s*training)\b", RegexOptions.IgnoreCase)),
        (Section.Experience, new Regex(@"^(experience|work experience|professional experience|employment|employment history|work history|career history)\b", RegexOptions.IgnoreCase)),
        (Section.Certifications, new Regex(@"^(certifications?|certificates?|licen[cs]es)\b", RegexOptions.IgnoreCase)),
        (Section.Languages, new Regex(@"^languages?\b", RegexOptions.IgnoreCase)),
        (Section.Projects, new Regex(@"^(projects?|personal projects|key projects)\b", RegexOptions.IgnoreCase)),
        (Section.Skills, new Regex(@"^(skills|technical skills|core skills|competencies|key skills|tools)\b", RegexOptions.IgnoreCase)),
        (Section.Other, new Regex(@"^(summary|profile|objective|about me|contact|references|interests|hobbies|awards|volunteer)", RegexOptions.IgnoreCase))
    ];

    private static readonly Regex Email = new(@"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}", RegexOptions.Compiled);
    private static readonly Regex Phone = new(@"(?<!\d)\+?\d[\d\s\-().]{7,16}\d(?!\d)", RegexOptions.Compiled);
    private static readonly Regex Link = new(@"(https?://[^\s,;]+|(?:www\.)?(?:linkedin\.com|github\.com|gitlab\.com|behance\.net)/[^\s,;]+)", RegexOptions.IgnoreCase | RegexOptions.Compiled);
    private static readonly Regex YearsStatement = new(@"(\d{1,2})\s*\+?\s*(?:years?|yrs?)\b(?:\s+of)?(?:\s+\w+){0,3}\s+experience|experience\s*(?:of|:)?\s*(\d{1,2})\s*\+?\s*(?:years?|yrs?)", RegexOptions.IgnoreCase | RegexOptions.Compiled);

    private const string MonthPattern = @"(?:jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)[a-z]*\.?";
    private static readonly Regex DateRange = new(
        $@"(?:(?<m1>{MonthPattern})\s+|(?<n1>\d{{1,2}})[/\-.])?(?<y1>(?:19|20)\d{{2}})\s*(?:-|–|—|to|until)\s*(?:(?<present>present|current|now|today)|(?:(?<m2>{MonthPattern})\s+|(?<n2>\d{{1,2}})[/\-.])?(?<y2>(?:19|20)\d{{2}}))",
        RegexOptions.IgnoreCase | RegexOptions.Compiled);

    public static CvParsedData Parse(string text, DateTime? now = null)
    {
        var today = now ?? DateTime.UtcNow;
        var data = new CvParsedData();
        var lines = text.Split('\n').Select(l => l.Trim()).Where(l => l.Length > 0).ToList();

        // Section assignment by headings.
        var sections = new Dictionary<Section, List<string>>();
        var currentSection = Section.None;
        foreach (var line in lines)
        {
            var heading = line.Length <= 40 ? Headings.FirstOrDefault(h => h.Rx.IsMatch(line.TrimEnd(':'))) : default;
            if (heading.Rx != null)
            {
                currentSection = heading.Section;
                // "Skills: C#, SQL" — keep the content after the colon.
                var colon = line.IndexOf(':');
                if (colon > 0 && colon < line.Length - 1) Add(sections, currentSection, line[(colon + 1)..].Trim());
                continue;
            }
            Add(sections, currentSection, line);
        }

        data.Emails = Email.Matches(text).Select(m => m.Value).Distinct(StringComparer.OrdinalIgnoreCase).Take(5).ToList();
        data.Phones = Phone.Matches(text).Select(m => m.Value.Trim()).Where(p => p.Count(char.IsDigit) is >= 8 and <= 15)
            .Where(p => !DateRange.IsMatch(p)).Distinct().Take(5).ToList();
        data.Links = Link.Matches(text).Select(m => m.Value.TrimEnd('.', ')')).Distinct(StringComparer.OrdinalIgnoreCase).Take(10).ToList();

        // Skills: catalog matches anywhere + explicit items of the Skills section.
        var skills = SkillCatalog.FindSkills(text).ToList();
        foreach (var item in Get(sections, Section.Skills).SelectMany(l => Regex.Split(l, @"[,;•|·▪●/]|\s{2,}")))
        {
            var s = item.Trim(' ', '-', '*', '.', ':');
            if (s.Length is >= 2 and <= 40 && s.Count(char.IsLetter) >= 1) skills.Add(SkillCatalog.Canonical(s));
        }
        data.Skills = skills.DistinctBy(s => s.ToLowerInvariant()).Take(60).ToList();

        data.EducationEntries = Get(sections, Section.Education).Take(15).Select(Cap).ToList();
        data.HighestEducation = DetectEducation(text);
        data.ExperienceEntries = Get(sections, Section.Experience).Take(20).Select(Cap).ToList();
        data.YearsOfExperience = DetectYears(text, Get(sections, Section.Experience), today);
        data.Projects = Get(sections, Section.Projects).Take(15).Select(Cap).ToList();

        var certs = Get(sections, Section.Certifications).Take(15).Select(Cap).ToList();
        foreach (var known in SkillCatalog.Certifications)
            if (Regex.IsMatch(text, "(?<![A-Za-z])" + Regex.Escape(known) + "(?![A-Za-z])", RegexOptions.IgnoreCase) &&
                !certs.Any(c => c.Contains(known, StringComparison.OrdinalIgnoreCase)))
                certs.Add(known);
        data.Certifications = certs.Take(20).ToList();

        var languageLines = Get(sections, Section.Languages);
        var languages = SkillCatalog.Languages
            .Where(l => languageLines.Any(line => line.Contains(l, StringComparison.OrdinalIgnoreCase))).ToList();
        data.Languages = languages;
        return data;
    }

    public static EducationLevel? DetectEducation(string text)
    {
        var t = text.ToLowerInvariant();
        if (Regex.IsMatch(t, @"\b(ph\.?\s?d|doctorate|doctor of philosophy|d\.phil)\b")) return EducationLevel.Doctorate;
        if (Regex.IsMatch(t, @"\b(master'?s?|m\.?\s?sc|msc|mba|m\.?\s?eng|meng|m\.?\s?a\b|magister)\b")) return EducationLevel.Master;
        if (Regex.IsMatch(t, @"\b(bachelor'?s?|b\.?\s?sc|bsc|b\.?\s?eng|beng|b\.?\s?tech|btech|b\.?\s?a\b|b\.?\s?com|licen[cs]e degree|undergraduate degree)\b")) return EducationLevel.Bachelor;
        if (Regex.IsMatch(t, @"\b(diploma|associate degree|associate'?s degree)\b")) return EducationLevel.Diploma;
        if (Regex.IsMatch(t, @"\b(high school|secondary school|thanaweya|baccalaureate)\b")) return EducationLevel.HighSchool;
        return null;
    }

    /// <summary>
    /// Years of experience = max(explicit "N years of experience" statements, merged date ranges in the
    /// Experience section). Overlapping jobs are not double counted.
    /// </summary>
    public static double? DetectYears(string fullText, List<string> experienceLines, DateTime today)
    {
        double? explicitYears = YearsStatement.Matches(fullText)
            .Select(m => int.TryParse(m.Groups[1].Success ? m.Groups[1].Value : m.Groups[2].Value, out var y) ? y : 0)
            .Where(y => y is > 0 and <= 50).Select(y => (double?)y).DefaultIfEmpty(null).Max();

        var ranges = new List<(DateTime Start, DateTime End)>();
        foreach (Match m in DateRange.Matches(string.Join("\n", experienceLines)))
        {
            var start = new DateTime(int.Parse(m.Groups["y1"].Value), MonthOf(m.Groups["m1"].Value, m.Groups["n1"].Value) ?? 1, 1);
            DateTime end;
            if (m.Groups["present"].Success) end = today;
            else end = new DateTime(int.Parse(m.Groups["y2"].Value), MonthOf(m.Groups["m2"].Value, m.Groups["n2"].Value) ?? 12, 1);
            if (end > today) end = today;
            if (end > start && (end - start).TotalDays < 50 * 366) ranges.Add((start, end));
        }

        double? rangeYears = null;
        if (ranges.Count > 0)
        {
            var merged = new List<(DateTime Start, DateTime End)>();
            foreach (var r in ranges.OrderBy(r => r.Start))
            {
                if (merged.Count > 0 && r.Start <= merged[^1].End)
                    merged[^1] = (merged[^1].Start, r.End > merged[^1].End ? r.End : merged[^1].End);
                else merged.Add(r);
            }
            rangeYears = Math.Round(merged.Sum(r => (r.End - r.Start).TotalDays) / 365.25, 1);
        }

        if (explicitYears == null && rangeYears == null) return null;
        return Math.Min(50, Math.Max(explicitYears ?? 0, rangeYears ?? 0));
    }

    private static int? MonthOf(string name, string number)
    {
        if (int.TryParse(number, out var n) && n is >= 1 and <= 12) return n;
        if (string.IsNullOrEmpty(name)) return null;
        var key = name.ToLowerInvariant()[..3];
        var idx = Array.IndexOf(["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"], key);
        return idx >= 0 ? idx + 1 : null;
    }

    private static void Add(Dictionary<Section, List<string>> d, Section s, string line)
    {
        if (!d.TryGetValue(s, out var list)) d[s] = list = [];
        list.Add(line);
    }

    private static List<string> Get(Dictionary<Section, List<string>> d, Section s) => d.TryGetValue(s, out var l) ? l : [];

    private static string Cap(string s) => s.Length > 200 ? s[..200] : s;
}
