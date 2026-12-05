using System.Net.Http.Headers;
using DocumentFormat.OpenXml;
using DocumentFormat.OpenXml.Packaging;
using DocumentFormat.OpenXml.Wordprocessing;
using HRHiringSystemAPI.Services;
using PdfSharp.Drawing;
using PdfSharp.Pdf;

namespace HRHiringSystemAPI.Tests.Infrastructure;

/// <summary>Generates real PDF/DOCX CV files in memory for upload tests.</summary>
public static class TestDocuments
{
    public static readonly string[] SampleCv =
    [
        "Sara Ahmed",
        "sara.ahmed@example.com | +20 100 000 0000 | Cairo, Egypt",
        "SUMMARY",
        "Backend developer with 5 years of experience building web APIs.",
        "SKILLS",
        "C#, ASP.NET Core, SQL Server, Docker, Git, REST APIs, Azure",
        "EXPERIENCE",
        "Senior Backend Developer, Nile Tech — Jan 2021 - Present",
        "Backend Developer, Delta Soft — Jan 2019 - Dec 2020",
        "EDUCATION",
        "Bachelor of Computer Science, Cairo University, 2014 - 2018",
        "CERTIFICATIONS",
        "Microsoft Certified: Azure Developer Associate",
        "LANGUAGES",
        "Arabic (Native), English (Fluent)"
    ];

    public static byte[] Docx(IEnumerable<string>? lines = null)
    {
        using var ms = new MemoryStream();
        using (var doc = WordprocessingDocument.Create(ms, WordprocessingDocumentType.Document))
        {
            var main = doc.AddMainDocumentPart();
            main.Document = new Document(new Body((lines ?? SampleCv).Select(l => new Paragraph(new Run(new Text(l))))));
            main.Document.Save();
        }
        return ms.ToArray();
    }

    public static byte[] Pdf(IEnumerable<string>? lines = null)
    {
        PdfFonts.EnsureConfigured();
        using var pdf = new PdfDocument();
        var page = pdf.AddPage();
        using (var gfx = XGraphics.FromPdfPage(page))
        {
            var font = new XFont(PdfFonts.Family, 11);
            var y = 40.0;
            foreach (var line in lines ?? SampleCv)
            {
                gfx.DrawString(line, font, XBrushes.Black, new XPoint(40, y));
                y += 18;
            }
        }
        using var ms = new MemoryStream();
        pdf.Save(ms, false);
        return ms.ToArray();
    }

    public static MultipartFormDataContent Form(byte[] bytes, string fileName, string contentType)
    {
        var content = new ByteArrayContent(bytes);
        content.Headers.ContentType = new MediaTypeHeaderValue(contentType);
        return new MultipartFormDataContent { { content, "file", fileName } };
    }

    public const string PdfType = "application/pdf";
    public const string DocxType = "application/vnd.openxmlformats-officedocument.wordprocessingml.document";
}
