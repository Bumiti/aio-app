using System.Globalization;
using System.Text.Json;
using Microsoft.Extensions.Caching.Memory;

internal static class Forecast
{
    internal record Position(decimal Latitude, decimal Longitude);

    public static void Map(WebApplication app, AccountStore accounts)
    {
        app.MapPost("/api/account/weather", async (HttpContext http, Position pos, IHttpClientFactory clients, IMemoryCache cache, CancellationToken ct) =>
        {
            var user = await accounts.Authenticate(AccountEndpoints.Token(http.Request), ct);
            if (user == null) return Results.Unauthorized();
            http.Items[typeof(Account)] = user;
            var key = app.Configuration["Weather:AccuWeatherKey"];
            if (string.IsNullOrWhiteSpace(key)) return Results.NoContent();
            if (pos.Latitude is < -90 or > 90 || pos.Longitude is < -180 or > 180) return Results.BadRequest();
            var point = string.Create(CultureInfo.InvariantCulture, $"{pos.Latitude:F2},{pos.Longitude:F2}");
            if (cache.TryGetValue(point, out object? saved)) return Results.Ok(saved);
            using var client = clients.CreateClient("weather");
            client.BaseAddress = new Uri("https://dataservice.accuweather.com/");
            client.DefaultRequestHeaders.TryAddWithoutValidation("Authorization", key);
            Task<JsonElement> Get(string path) => client.GetFromJsonAsync<JsonElement>(path, ct);
            try
            {
                var place = await Get($"locations/v1/geoposition/search?q={point}&language=vi-vn");
                var id = Uri.EscapeDataString(place.GetProperty("Key").GetString()!);
                var readings = await Task.WhenAll(Get($"currentconditions/v1/{id}?details=true&language=vi-vn"),
                    Get($"forecasts/v1/hourly/12hour/{id}?metric=true&language=vi-vn"),
                    Get($"forecasts/v1/daily/5day/{id}?metric=true&language=vi-vn"));
                var now = readings[0][0];
                var hourly = readings[1].EnumerateArray().Select(x => new
                {
                    time = x.GetProperty("DateTime").GetString(),
                    temp = x.GetProperty("Temperature").GetProperty("Value"),
                    text = x.GetProperty("IconPhrase"),
                    icon = x.GetProperty("WeatherIcon"),
                    rain = x.GetProperty("PrecipitationProbability")
                }).ToArray();
                var daily = readings[2].GetProperty("DailyForecasts").EnumerateArray().Select(x => new
                {
                    time = x.GetProperty("Date"),
                    high = x.GetProperty("Temperature").GetProperty("Maximum").GetProperty("Value"),
                    low = x.GetProperty("Temperature").GetProperty("Minimum").GetProperty("Value"),
                    text = x.GetProperty("Day").GetProperty("IconPhrase"),
                    icon = x.GetProperty("Day").GetProperty("Icon")
                }).ToArray();
                var result = new
                {
                    source = "AccuWeather",
                    link = now.GetProperty("MobileLink"),
                    city = place.GetProperty("LocalizedName"),
                    temp = now.GetProperty("Temperature").GetProperty("Metric").GetProperty("Value"),
                    feels = now.GetProperty("RealFeelTemperature").GetProperty("Metric").GetProperty("Value"),
                    humidity = now.GetProperty("RelativeHumidity"),
                    wind = now.GetProperty("Wind").GetProperty("Speed").GetProperty("Metric").GetProperty("Value"),
                    text = now.GetProperty("WeatherText"),
                    icon = now.GetProperty("WeatherIcon"),
                    hourly,
                    daily
                };
                cache.Set(point, result, TimeSpan.FromMinutes(30));
                return Results.Ok(result);
            }
            catch (Exception e) when (!ct.IsCancellationRequested && e is HttpRequestException or JsonException or TaskCanceledException or InvalidOperationException or KeyNotFoundException or IndexOutOfRangeException)
            {
                return Results.StatusCode(502);
            }
        }).RequireRateLimiting("weather");
    }
}
