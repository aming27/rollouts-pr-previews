// Orders.Api: a tiny API used to demo header-routed PR previews with Argo Rollouts.
// Canary flow on main: header route -> analysis -> manual promote -> 50% -> 100%.
// The same image also runs as "storefront", which calls "orders" through the gateway.
// That call is how the demo shows header propagation across namespaces.

const string Greeting = "Hello from orders v1"; // <- change this in a PR to see your preview

var builder = WebApplication.CreateBuilder(args);

string Env(string key, string fallback = "") =>
    Environment.GetEnvironmentVariable(key) is { Length: > 0 } v ? v : fallback;

var serviceName    = Env("SERVICE_NAME", "orders");
var version        = Env("APP_VERSION", "dev");
var previewId      = Env("PREVIEW_ID");                       // empty => stable
var previewHeader  = Env("PREVIEW_HEADER", "x-preview");
var downstreamUrl  = Env("DOWNSTREAM_URL");                   // e.g. http://test-gateway.envoy-gateway-system
var downstreamHost = Env("DOWNSTREAM_HOST");                  // e.g. orders.test.local
var propagate      = Env("PROPAGATE_PREVIEW_HEADER", "true") == "true";
var simulateBroken = Env("SIMULATE_FAILURE") == "true";

builder.Services.AddHttpContextAccessor();
builder.Services.AddTransient(sp =>
    new PreviewHeaderHandler(sp.GetRequiredService<IHttpContextAccessor>(), previewHeader, propagate));
builder.Services.AddHttpClient("downstream", c =>
{
    if (downstreamUrl.Length > 0) c.BaseAddress = new Uri(downstreamUrl);
    if (downstreamHost.Length > 0) c.DefaultRequestHeaders.Host = downstreamHost;
    c.Timeout = TimeSpan.FromSeconds(5);
}).AddHttpMessageHandler<PreviewHeaderHandler>();

var app = builder.Build();

object Identity(HttpContext ctx) => new
{
    service = serviceName,
    greeting = Greeting,
    version,
    track = previewId.Length > 0 ? previewId : "stable",
    pod = Environment.MachineName,
    receivedHeader = ctx.Request.Headers[previewHeader].ToString() is { Length: > 0 } h ? h : null,
};

app.MapGet("/", (HttpContext ctx) => Results.Ok(Identity(ctx)));

// Readiness is always OK. /health is what the AnalysisTemplate checks,
// so a broken change still gets pods, and Rollouts is what stops it.
app.MapGet("/ready", () => Results.Ok());
app.MapGet("/health", () => Results.Ok(new { status = simulateBroken ? "degraded" : "ok" }));

app.MapGet("/api/orders", async (HttpContext ctx, IHttpClientFactory http) =>
{
    object? downstream = null;
    if (downstreamUrl.Length > 0)
    {
        try { downstream = await http.CreateClient("downstream").GetFromJsonAsync<object>("/"); }
        catch (Exception ex) { downstream = new { error = ex.Message }; }
    }
    return Results.Ok(new
    {
        handledBy = Identity(ctx),
        orders = new[] { new { id = 1, item = "coffee" }, new { id = 2, item = "croissant" } },
        downstream,
    });
});

app.Run();

/// Copies the preview header from the incoming request to outgoing calls.
/// If PROPAGATE_PREVIEW_HEADER=false, the call silently lands on the stable version
/// (failure scenario #1 in the talk).
sealed class PreviewHeaderHandler(IHttpContextAccessor accessor, string header, bool enabled) : DelegatingHandler
{
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
    {
        if (enabled && accessor.HttpContext?.Request.Headers.TryGetValue(header, out var value) == true)
            request.Headers.TryAddWithoutValidation(header, value.ToString());
        return base.SendAsync(request, ct);
    }
}
