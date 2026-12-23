pragma Singleton

import QtQuick
import Quickshell

// Weather from Open-Meteo, for the city in the settings or for where the internet
// connection seems to be. Fresh every half hour.
Singleton {
    id: root

    readonly property bool enabled: Settings.weather.useLocation || Settings.weather.city !== ""
    property string place: ""
    property bool loading: false
    property string error: ""
    property double updated: 0

    property var current: null                  // { code, day, isDay, temp, feels, humidity, wind }
    property var days: []                       // [{ date, code, min, max, rain, sunrise, sunset }]
    readonly property var today: days[0] ?? null

    // Drizzle, rain, showers and thunder all mean: water is falling outside
    readonly property bool raining: {
        const c = current?.code ?? -1;
        return (c >= 51 && c <= 67) || (c >= 80 && c <= 82) || c >= 95;
    }

    // WMO weather codes, up to and including
    readonly property var sky: [
        [0, "Clear", "clear_day", "clear_night"], [1, "Mostly clear", "clear_day", "clear_night"], [2, "Partly cloudy", "partly_cloudy_day", "partly_cloudy_night"],
        [3, "Cloudy", "cloud"], [48, "Fog", "foggy"], [57, "Drizzle", "rainy_light"], [67, "Rain", "rainy"], [77, "Snow", "weather_snowy"],
        [82, "Showers", "rainy_heavy"], [86, "Snow showers", "weather_snowy"], [99, "Thunderstorm", "thunderstorm"]
    ]
    function describe(code, day) {
        const s = sky.find(x => code <= x[0]) ?? [0, "Unknown", "cloud"];
        return { text: s[1], icon: day === false && s[3] ? s[3] : s[2] };
    }

    function refreshIfOld() { if (enabled && Date.now() - updated > 1500000) refresh(); }
    function refresh() {
        if (loading || !enabled) return;
        loading = true;
        error = "";
        if (Settings.weather.useLocation)
            ask("https://ipapi.co/json/", d => forecast(d.latitude, d.longitude, d.city), "Couldn't tell where you are");
        else
            ask("https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(Settings.weather.city),
                d => forecast(d.results?.[0]?.latitude, d.results?.[0]?.longitude, d.results?.[0]?.name), "City not found");
    }

    function forecast(lat, lon, name) {
        if (lat === undefined || lon === undefined) return fail(Settings.weather.useLocation ? "Couldn't tell where you are" : "City not found");
        ask(`https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&timezone=auto&forecast_days=7`
            + "&current=weather_code,is_day,temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m"
            + "&daily=weather_code,temperature_2m_min,temperature_2m_max,precipitation_probability_max,sunrise,sunset", d => {
            const c = d.current, y = d.daily;
            place = name ?? "";
            current = { code: c.weather_code, day: c.is_day === 1, isDay: c.is_day === 1, temp: Math.round(c.temperature_2m), feels: Math.round(c.apparent_temperature),
                        humidity: c.relative_humidity_2m, wind: Math.round(c.wind_speed_10m) };
            days = y.time.map((t, i) => ({ date: t, code: y.weather_code[i], min: Math.round(y.temperature_2m_min[i]), max: Math.round(y.temperature_2m_max[i]),
                                           rain: y.precipitation_probability_max[i], sunrise: y.sunrise[i], sunset: y.sunset[i] }));
            updated = Date.now();
            loading = false;
        }, "The weather service gave no answer");
    }

    function fail(why) { error = why; loading = false; }
    function ask(url, then, otherwise) {
        const r = new XMLHttpRequest();
        r.open("GET", url);
        r.setRequestHeader("User-Agent", "nex-shell/1.0");     // Qt's own name gets a challenge page instead of an answer
        r.onload = () => {
            let d = null;
            try { d = r.status === 200 ? JSON.parse(r.responseText) : null; } catch (e) {}
            if (d) then(d);
            else fail(otherwise);
        };
        r.onerror = () => fail(otherwise);
        r.send();
    }

    // Without a network at login it tries again every minute until it has something
    Timer { interval: root.current ? 1800000 : 60000; repeat: true; running: Settings.ready && root.enabled; triggeredOnStart: true; onTriggered: root.refresh() }
    Connections {
        target: Settings.weather
        function onCityChanged() { again.restart(); }
        function onUseLocationChanged() { again.restart(); }
    }
    Timer { id: again; interval: 800; onTriggered: root.refresh() }
}
