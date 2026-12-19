using System.Net;
using System.Net.Http.Json;

// Exercise the production client offline. The Node test runs the actual .gs with these requests.
static void Check(bool ok)
{
    if (!ok) throw new InvalidOperationException("Unexpected OTP provider result.");
}

var settings = new ConfigurationManager();
Check(OtpMail.Configure(settings) is null);
settings["Mail:ApiKey"] = "mock";
settings["Mail:From"] = "Test <test@example.org>";
using var resend = new HttpClient(new Fake(req =>
{
    Check(req.RequestUri!.Host == "api.resend.com" && req.Headers.Authorization?.Parameter == "mock");
    return new HttpResponseMessage(HttpStatusCode.OK);
}));
Check(await OtpMail.Configure(settings)!.Send(resend, "reader@example.org", "reset", "01234567", default));
const string url = "https://script.google.com/macros/s/DEMO/exec";
settings["Mail:GoogleUrl"] = url;
Check(OtpMail.Configure(settings) is null);
settings["Mail:GoogleKey"] = new string('x', 40);
foreach (var invalid in new[] { url + "?a=b", url.Replace("https:", "http:"), url.Replace(".com/", ".com.invalid/") })
{
    settings["Mail:GoogleUrl"] = invalid;
    Check(OtpMail.Configure(settings) is null);
}
settings["Mail:GoogleUrl"] = url;
var gmail = OtpMail.Configure(settings)!;
foreach (var purpose in new[] { "bind", "register", "reset" })
{
    using var client = new HttpClient(new Fake(req =>
    {
        Check(req.Headers.Authorization == null);
        if (req.Method == HttpMethod.Get)
        {
            Check(req.RequestUri!.Host == "script.googleusercontent.com" && req.Content == null);
            return new HttpResponseMessage { Content = JsonContent.Create(new { ok = true }) };
        }
        Check(req.RequestUri!.AbsoluteUri == url && req.Method == HttpMethod.Post);
        var body = req.Content!.ReadAsStringAsync().GetAwaiter().GetResult();
        Check(!body.Contains(settings["Mail:GoogleKey"]!));
        Console.WriteLine(body);
        return new HttpResponseMessage(HttpStatusCode.Found)
        {
            Headers = { Location = new Uri("https://script.googleusercontent.com/macros/echo?demo=1") }
        };
    }));
    Check(await gmail.Send(client, "reader+otp@example.org", purpose, "01234567", default));
}
foreach (var failure in new HttpResponseMessage[] {
    new(HttpStatusCode.Found) { Headers = { Location = new Uri("https://accounts.google.com/login") } },
    new(HttpStatusCode.Forbidden), new() { Content = new StringContent("Login required") },
    new() { Content = JsonContent.Create(new { ok = false }) }
})
{
    using var client = new HttpClient(new Fake(req =>
    {
        Check(req.Method == HttpMethod.Post);
        return failure;
    }));
    Check(!await gmail.Send(client, "reader@example.org", "bind", "01234567", default));
}

sealed class Fake(Func<HttpRequestMessage, HttpResponseMessage> send) : HttpMessageHandler
{
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken token)
        => Task.FromResult(send(request));
}
