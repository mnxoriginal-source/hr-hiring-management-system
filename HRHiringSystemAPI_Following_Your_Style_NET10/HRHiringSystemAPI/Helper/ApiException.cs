using Microsoft.AspNetCore.Diagnostics;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HRHiringSystemAPI.Helper;

/// <summary>
/// Expected business error. Converted to an RFC 7807 ProblemDetails response by
/// <see cref="GlobalExceptionHandler"/> with a stable machine-readable <c>code</c>.
/// </summary>
public class ApiException : Exception
{
    public int StatusCode { get; }
    public string Code { get; }
    public IDictionary<string, string[]>? Errors { get; }

    public ApiException(int statusCode, string code, string message, IDictionary<string, string[]>? errors = null)
        : base(message)
    {
        StatusCode = statusCode;
        Code = code;
        Errors = errors;
    }

    public static ApiException NotFound(string what) => new(404, "not_found", $"{what} was not found.");
    public static ApiException Forbidden(string message = "You do not have permission to perform this action.") => new(403, "forbidden", message);
    public static ApiException Conflict(string message, string code = "conflict") => new(409, code, message);
    public static ApiException BadRequest(string message, string code = "bad_request") => new(400, code, message);
    public static ApiException Validation(string field, string message) =>
        new(400, "validation_failed", message, new Dictionary<string, string[]> { [field] = [message] });
    public static ApiException Unauthorized(string message, string code = "unauthorized") => new(401, code, message);
}

/// <summary>
/// Converts every exception into a consistent ProblemDetails body. Internal details
/// (stack traces, SQL errors) are logged but never returned to the client.
/// </summary>
public class GlobalExceptionHandler(ILogger<GlobalExceptionHandler> logger, IProblemDetailsService problemDetails) : IExceptionHandler
{
    public async ValueTask<bool> TryHandleAsync(HttpContext context, Exception exception, CancellationToken ct)
    {
        ProblemDetails problem;
        switch (exception)
        {
            case ApiException api:
                problem = new ProblemDetails { Status = api.StatusCode, Title = TitleFor(api.StatusCode), Detail = api.Message };
                problem.Extensions["code"] = api.Code;
                if (api.Errors != null) problem.Extensions["errors"] = api.Errors;
                break;
            case DbUpdateConcurrencyException:
                problem = new ProblemDetails { Status = 409, Title = "Conflict", Detail = "The record was changed by someone else. Reload and try again." };
                problem.Extensions["code"] = "concurrency_conflict";
                break;
            case BadHttpRequestException bad:
                problem = new ProblemDetails { Status = bad.StatusCode, Title = TitleFor(bad.StatusCode), Detail = "The request could not be processed." };
                problem.Extensions["code"] = "bad_request";
                break;
            case OperationCanceledException when context.RequestAborted.IsCancellationRequested:
                return true; // client went away
            default:
                logger.LogError(exception, "Unhandled exception for {Method} {Path}", context.Request.Method, context.Request.Path);
                problem = new ProblemDetails { Status = 500, Title = "Server error", Detail = "An unexpected error occurred. Please try again later." };
                problem.Extensions["code"] = "server_error";
                break;
        }

        problem.Extensions["traceId"] = context.TraceIdentifier;
        context.Response.StatusCode = problem.Status ?? 500;
        return await problemDetails.TryWriteAsync(new ProblemDetailsContext { HttpContext = context, ProblemDetails = problem, Exception = exception });
    }

    private static string TitleFor(int status) => status switch
    {
        400 => "Bad request",
        401 => "Unauthorized",
        403 => "Forbidden",
        404 => "Not found",
        409 => "Conflict",
        413 => "Payload too large",
        429 => "Too many requests",
        _ => "Error"
    };
}
