// Pure model shared by the QML frontend and offline Node tests.
function remaining(window) {
    if (!window || typeof window.usedPercent !== "number" || !isFinite(window.usedPercent)) return null;
    // A provider can describe a window it cannot measure: Claude emits a synthetic placeholder
    // when its web API reports no session. Core drops those rather than reading them as quota.
    if (window.isSyntheticPlaceholder === true) return null;
    return Math.round(Math.max(0, Math.min(100, 100 - window.usedPercent)));
}

// Zed reports an overdue invoice and Antigravity a reset-only pool, both carrying a full
// usedPercent with usageKnown false. They are context, not quota.
function measured(entry) {
    return !!entry && typeof entry.id === "string" && entry.id.trim() !== "" &&
        entry.usageKnown !== false && remaining(entry.window) !== null;
}

function antigravityQuotaFamily(extra) {
    if (extra.id.indexOf("antigravity-quota-summary-") !== 0) return "";
    var id = extra.id.toLowerCase();
    if (id.indexOf("gemini") !== -1) return "gemini";
    if (/3p|third-party/.test(id)) return "claude-gpt";
    var title = String(extra.title || "");
    if (/gemini/i.test(title)) return "gemini";
    if (/claude|gpt/i.test(title)) return "claude-gpt";
    return "";
}

function ordinaryGeminiQuota(extra) {
    return /^antigravity-quota-summary-gemini-(session|5h|5-hour|five hour|five-hour|weekly)( limit)?$/.test(
        extra.id.toLowerCase().replace(/_/g, "-"));
}

// Duration name for a reported cadence; empty when the provider omits window metadata.
function cadenceLabel(minutes) {
    if (!minutes || minutes <= 0) return "";
    // The 7-day window is the familiar weekly limit; name it that way for every provider.
    if (minutes === 10080) return qsTr("Weekly");
    if (minutes >= 1440) return qsTr("%1 day").arg(Math.round(minutes / 1440));
    if (minutes % 60 === 0) return qsTr("%1 hour").arg(minutes / 60);
    return qsTr("%1 min").arg(minutes);
}

function rows(text, showIdentity) {
    var decoded = JSON.parse(text);
    var entries = Array.isArray(decoded) ? decoded : [decoded];
    if (!entries.length || entries.some(function(e) { return !e || typeof e.provider !== "string"; }))
        throw new Error("Invalid usage response");
    return entries.map(function(entry) {
        var usage = entry.usage || {};
        var identity = usage.identity || {};
        var windows = [];
        var extras = (Array.isArray(usage.extraRateWindows) ? usage.extraRateWindows : []).filter(measured);
        // Antigravity lists every pool as a quota-summary extra and copies one per model family
        // into its positional windows. Show each representative in its positional slot under
        // the family's title and drop its extra copy: the tray and summary read the leading
        // windows, and the extra limit below must not hide a representative. The row keeps the
        // pool's own key, so its alert history follows it when another pool becomes binding.
        // Families are matched as Core selects them, because two families can report equal values.
        var families = {primary: "gemini", secondary: "claude-gpt"};
        var represented = [];
        ["primary", "secondary", "tertiary"].forEach(function(key, index) {
            var window = usage[key];
            var left = remaining(window);
            if (left === null) return;
            var copy = entry.provider === "antigravity" && families[key] ? extras.filter(function(extra) {
                return antigravityQuotaFamily(extra) === families[key] && represented.indexOf(extra) === -1 &&
                    extra.window.usedPercent === window.usedPercent &&
                    extra.window.windowMinutes === window.windowMinutes && extra.window.resetsAt === window.resetsAt;
            }).sort(function(a, b) {
                // Core prefers ordinary Gemini quota, then breaks ties by the case-insensitive title.
                return Number(ordinaryGeminiQuota(b)) - Number(ordinaryGeminiQuota(a)) ||
                    String(a.title || "").toLowerCase().localeCompare(String(b.title || "").toLowerCase());
            })[0] : null;
            if (copy) represented.push(copy);
            var suppliedLabel = entry.rateWindowLabels && entry.rateWindowLabels[key];
            var safeLabel = typeof suppliedLabel === "string" ? displayText(suppliedLabel, false).trim() : "";
            var label = (copy && displayText(copy.title, false).trim()) ||
                cadenceLabel(window.windowMinutes) || windowLabel(safeLabel) || [qsTr("Session"), qsTr("Weekly"), qsTr("Additional")][index];
            var pace = entry.pace && entry.pace[key] ? entry.pace[key] : null;
            windows.push({key: copy ? "extra:" + copy.id : key, label: label, minutes: number(window.windowMinutes),
                remaining: left, resetsAt: window.resetsAt || "", pace: pace ? paceText(pace, key) : "",
                paceExpected: pace ? number(pace.expectedUsedPercent) : null,
                paceDelta: pace ? number(pace.deltaPercent) : null});
        });
        // Extras come last: a consumer resolving a cadence by first match must still find the
        // provider's general window rather than a lane scoped to one model.
        extras.filter(function(extra) { return represented.indexOf(extra) === -1; })
            .slice(0, 8).forEach(function(extra) {
            var scopedWindow = extra.window;
            // These labels are exported over IPC, whose contract excludes account identity,
            // so a provider-supplied title is redacted whatever the display preference says.
            var label = displayText(extra.title, false).trim() ||
                cadenceLabel(scopedWindow.windowMinutes) || qsTr("Additional");
            windows.push({key: "extra:" + extra.id, label: label, minutes: number(scopedWindow.windowMinutes),
                remaining: remaining(scopedWindow), resetsAt: scopedWindow.resetsAt || "", pace: "",
                paceExpected: null, paceDelta: null, scoped: true});
        });
        return {
            provider: entry.provider,
            failed: !!entry.error,
            accountLabel: showIdentity ? String(identity.accountEmail || usage.accountEmail || "") : "",
            plan: displayText(identity.loginMethod || usage.loginMethod, false),
            status: entry.status ? statusText(entry.status.indicator) : "",
            statusAffected: entry.status && Array.isArray(entry.status.affectedComponents) ?
                entry.status.affectedComponents.slice(0, 4).map(function(name) { return displayText(name, false); }) : [],
            statusUrl: entry.status && /^https:\/\//.test(String(entry.status.url || "")) ? String(entry.status.url) : "",
            statusLevel: entry.status ? String(entry.status.indicator || "unknown") : "unknown",
            details: Array.isArray(usage.details) ? usage.details.slice(0, 8).map(function(section) {
                return {title: String(section.title || ""), rows: (section.rows || []).slice(0, 24).map(function(row) {
                    return {label: String(row.label || ""), value: displayText(row.value, showIdentity),
                        secondaryValue: displayText(row.secondaryValue, showIdentity)};
                }), chart: chart(section.chart)};
            }) : [],
            source: entry.source || "",
            windows: windows,
            updatedAt: usage.updatedAt || "",
            credits: entry.credits && typeof entry.credits.remaining === "number" ? entry.credits.remaining : null,
            extraUsage: providerCost(usage.providerCost),
            resetCredits: resetCredits(entry.resetCredits),
            error: entry.error ? usageError(entry.error) :
                windows.length ? "" : qsTr("No quota windows reported.")
        };
    });
}

function usageError(error) {
    // CLI error messages can contain account details or paths. Only use its structured error codes.
    if (error.kind === "config") return qsTr("CodexBar could not load its CLI configuration.");
    if (error.kind === "args") return qsTr("Check the provider and data source in Settings, then refresh.");
    if (error.reason === "rateLimited") return qsTr("The provider is limiting usage requests. Wait a few minutes before refreshing.");
    if (error.code === 2) return qsTr("The provider CLI was not found. Install it and try again.");
    if (error.code === 4) return qsTr("The usage request timed out. Check your connection and refresh.");
    return qsTr("Usage unavailable. Check this provider’s CodexBar login/configuration.");
}

function command(settings) {
    var provider = String(settings.provider || "codex");
    var args = [String(settings.executable || "codexbar"),
        "usage", "--format", "json", "--json-only"];
    if (provider !== "enabled") args.push("--provider", provider);
    var source = String(settings.source || "auto");
    if (source !== "auto") args.push("--source", source);
    if (settings.showStatus !== false) args.push("--status");
    if (["enabled", "all", "both"].indexOf(provider) === -1) {
        if (settings.allAccounts === true) args.push("--all-accounts");
        else if (Number.isInteger(Number(settings.accountIndex)) && Number(settings.accountIndex) > 0)
            args.push("--account-index", String(settings.accountIndex));
    }
    return args;
}

function displayText(value, showIdentity) {
    var text = String(value || "").slice(0, 500);
    return showIdentity ? text : text.replace(/[^\s@]+@[^\s@]+/g, "[hidden email]");
}

function chart(value) {
    if (!value || !Array.isArray(value.points)) return null;
    var points = value.points.slice(0, 120).filter(function(point) {
        return point && typeof point.value === "number" && isFinite(point.value);
    }).map(function(point) { return {label: String(point.label || ""), value: point.value}; });
    return {title: String(value.title || ""), unit: String(value.unit || ""),
        kind: value.kind === "line" ? "line" : "bars", points: points};
}

// Project the shared CLI inventory summary without copying credit identifiers or expiry policy.
function resetCredits(value) {
    if (!value || number(value.available) === null) return null;
    return {available: value.available, nextExpiresAt: value.nextExpiresAt || ""};
}

// Extra usage or prepaid balance reported beside quota windows; amounts only, no identity.
function providerCost(value) {
    if (!value || typeof value !== "object") return null;
    var result = {period: displayText(value.period, false).trim(), currency: displayText(value.currencyCode, false).trim(),
        used: number(value.used), limit: number(value.limit), balance: number(value.balance)};
    return result.used === null && result.limit === null && result.balance === null ? null : result;
}

function number(value) { return typeof value === "number" && isFinite(value) ? value : null; }

function money(value) { return number(value) === null ? qsTr("Unavailable") : "$" + value.toFixed(2); }

function count(value) {
    if (number(value) === null) return "—";
    var rounded = Math.round(value);
    var digits = Math.abs(rounded).toString();
    if (digits.indexOf("e") !== -1) return rounded.toString();
    var groups = [];
    // Qt 6.4's JS engine can replace a zero-width regex match twice. Group explicitly.
    while (digits.length > 3) {
        groups.unshift(digits.slice(-3));
        digits = digits.slice(0, -3);
    }
    groups.unshift(digits);
    return (rounded < 0 ? "-" : "") + groups.join(",");
}

function provenance(value) {
    return {listPriceEstimate: qsTr("List-price estimate"), actual: qsTr("Reported cost"), unknown: qsTr("Cost source unavailable")}[value] || value;
}

function costs(text, today) {
    if (!today) {
        var now = new Date();
        today = now.getFullYear() + "-" + String(now.getMonth() + 1).padStart(2, "0") + "-" + String(now.getDate()).padStart(2, "0");
    }
    var decoded = JSON.parse(text);
    if (!Array.isArray(decoded) || decoded.some(function(row) { return !row || typeof row.provider !== "string"; }))
        throw new Error("Invalid cost response");
    return decoded.map(function(row) {
        var totals = row.totals || {};
        var daily = Array.isArray(row.daily) ? row.daily.slice(-30) : [];
        var todayRow = daily.find(function(day) { return day.date === today; });
        return {provider: row.provider, today: todayRow ? number(todayRow.totalCost) :
                row.historyCoverageIsEstablished === true && !row.error ? 0 : null, month: number(row.last30DaysCostUSD),
            tokens: number(row.last30DaysTokens), input: number(totals.inputTokens), output: number(totals.outputTokens),
            cached: number(totals.cacheReadTokens), provenance: String(row.provenance || "unknown"),
            coverage: row.historyCoverageIsEstablished === true ? qsTr("Local history") : qsTr("History may be incomplete"),
            error: row.error ? qsTr("Local cost history unavailable") : "",
            chart: chart({title: qsTr("Recorded daily cost · USD"), unit: "USD", kind: "bars",
                points: daily.map(function(day) { return {label: day.date, value: day.totalCost}; })})};
    });
}

// Lane detection mirrors Core's ProviderUsagePresentation.standardSemanticWindows, so the bar
// follows the cadence a provider reports rather than a provider name or a slot position.
function tightest(windows) {
    return windows.slice().sort(function(a, b) { return a.remaining - b.remaining; })[0] || null;
}

function laneOfCadence(windows, matches) {
    // A provider can mark a set of extras as the summary of a cadence rather than caps beneath it:
    // Antigravity emits one per model family, ids carrying a quota-summary segment, and rows()
    // files the copied family under the pool's own key. Resolve across that whole set, or a
    // tighter family hides behind the one the provider copied. Percentages cannot stand in for
    // the marker: Claude's general weekly can coincide with one of its per-model caps.
    var summarised = windows.filter(function(item) {
        return matches(item) && item.key.indexOf("quota-summary") !== -1;
    });
    if (summarised.length) return tightest(summarised);
    var general = windows.filter(function(item) { return !item.scoped && matches(item); });
    if (general.length) return tightest(general);
    // A provider can publish only per-model lanes of a cadence and no general window; Antigravity
    // reports no general weekly at all. Core derives the lane as the most constrained of those.
    return tightest(windows.filter(function(item) { return item.scoped && matches(item); }));
}

function sessionWindow(windows) {
    return laneOfCadence(windows, function(item) { return item.minutes >= 60 && item.minutes <= 720; });
}

function weeklyWindow(windows) {
    return laneOfCadence(windows, function(item) { return item.minutes === 10080; });
}

// Compact cadence label: 10080 -> "7D", 300 -> "5H". A billing cycle is a real cadence and rarely
// a whole number of days, so name it in days rather than reporting 684H.
function laneLabel(minutes) {
    if (!minutes || minutes <= 0) return "";
    if (minutes >= 1440) return Math.round(minutes / 1440) + "D";
    if (minutes % 60 === 0) return (minutes / 60) + "H";
    return minutes + "M";
}

// Mirrors MenuBarDisplayText.paceText: positive is a deficit, negative a reserve. An unavailable
// pace stays unavailable; it is never reported as being on pace.
function paceDeltaText(delta) {
    if (number(delta) === null) return "";
    var value = Math.round(Math.abs(delta));
    return value === 0 ? "0%" : (delta >= 0 ? "+" : "-") + value + "%";
}

// Keep the first general window of each remaining cadence; Cursor lists its total before subquotas.
function otherCadences(windows, shown) {
    var covered = shown.filter(Boolean);
    var seen = {}, claimed = {};
    windows.forEach(function(item) { if (!item.scoped && item.minutes) claimed[item.minutes] = true; });
    var fallback = promotedFallback(windows);
    return windows.filter(function(item) {
        // An extra window is not always a sub-cap. Kimi delivers a subscription-only account's
        // whole quota this way, so let one stand in for a cadence no positional window claims.
        if (item.scoped && item !== fallback && (!item.minutes || claimed[item.minutes])) return false;
        var key = item.minutes ? String(item.minutes) : "named:" + item.label;
        if (seen[key] || covered.some(function(other) {
            return other === item || (item.minutes && other.minutes === item.minutes);
        })) return false;
        seen[key] = true;
        return true;
    }).sort(function(a, b) {
        // The stable sort leaves cadence-less windows in provider order, after timed windows.
        return (a.minutes || Infinity) - (b.minutes || Infinity) || 0;
    });
}

// Antigravity marks a compact fallback extra as its quota when neither model family has a pool
// to copy. Only that marked window stands in for the provider, so an image model at 1% cannot
// displace the text model, and once promoted it counts as the provider's own quota.
function promotedFallback(windows) {
    if (windows.some(function(item) { return !item.scoped; })) return null;
    return tightest(windows.filter(function(item) {
        return item.scoped && !item.minutes && item.key.indexOf("compact-fallback") !== -1;
    }));
}

function tightestGeneral(windows) {
    var fallback = promotedFallback(windows);
    return tightest(windows.filter(function(item) { return !item.scoped || item === fallback; }));
}

// Providers whose API labels a limit as one model's own budget. Such a cap shows even when it
// matches a lane; other extras, such as Antigravity's family pools, often repeat one.
var modelCaps = {claude: "extra:claude-weekly-scoped-", codex: "extra:codex-"};

// A cap scoped to one model earns bar space only while it binds harder than the general lane of
// its own cadence; Antigravity's per-model lanes report no cadence at all, so they are held to
// the provider's tightest general lane instead.
function bindingScope(item, session, weekly, windows) {
    var general = item.minutes === 10080 ? weekly
        : item.minutes >= 60 && item.minutes <= 720 ? session
        : null;
    // A cadence the bar derived from this very cap cannot be the lane it has to out-bind; hold it
    // to the provider's own quota instead, which includes a promoted compact fallback.
    if (!general || general === item) general = tightestGeneral(windows);
    return !general || item.remaining < general.remaining;
}

// One provider's bar text. Without `detail` this is the single leading percentage the adapter has
// always drawn, so an upgrade changes nothing until the preference is switched on.
function laneSegments(entry, mode, options) {
    var settings = options || {};
    var windows = entry.windows || [];
    var session = sessionWindow(windows);
    var weekly = weeklyWindow(windows);
    var segments = [], rendered = [];
    if (!settings.detail) {
        if (windows.length) {
            segments.push(quotaValue(windows[0].remaining, mode) + "%");
            rendered = [windows[0]];
        }
    } else {
        if (session) segments.push(laneLabel(session.minutes) + " " + quotaValue(session.remaining, mode) + "%");
        if (weekly) segments.push(laneLabel(weekly.minutes) + " " + quotaValue(weekly.remaining, mode) + "%");
        // A provider's own quota can use neither cadence: Cursor bills on a monthly cycle beside a
        // weekly allowance, so every cadence it reports itself gets a lane.
        var extra = otherCadences(windows, [session, weekly]);
        extra.forEach(function(item) {
            segments.push((laneLabel(item.minutes) || item.label) + " " + quotaValue(item.remaining, mode) + "%");
        });
        rendered = [session, weekly].concat(extra);
    }
    // A scoped cap is named by the provider, not by its cadence, because it usually shares one
    // with the general lane beside it. The bar drops the qualifier the provider appends.
    windows.forEach(function(item) {
        if (!settings.scopedCaps || !item.scoped || rendered.indexOf(item) !== -1) return;
        var prefix = modelCaps[entry.provider];
        if (!(prefix && item.key.indexOf(prefix) === 0) && !bindingScope(item, session, weekly, windows)) return;
        segments.push(item.label.replace(/\s+only$/i, "") + " " + quotaValue(item.remaining, mode) + "%");
    });
    // Pace belongs to the weekly window, not to whichever lane is most constrained, and it stays
    // last so the quota lanes read together. An unavailable pace gets no segment at all.
    if (settings.detail && settings.pace !== false && weekly && paceDeltaText(weekly.paceDelta))
        segments.push(paceDeltaText(weekly.paceDelta));
    return segments;
}

// Share the same labels and display limit between text and logo adapters. `maxProviders` is
// display only: the providers it hides are still polled, listed in the popup and notified about.
function barSegments(entries, mode, options) {
    var limit = number((options || {}).maxProviders);
    if (limit === null) limit = 2;
    return (limit > 0 ? entries.slice(0, limit) : entries).map(function(entry) {
        var segments = laneSegments(entry, mode, options);
        return {provider: entry.provider,
            tag: entry.provider === "codex" ? "CX" : entry.provider === "claude" ? "CL" : entry.provider,
            text: segments.length ? segments.join(" · ") : "—"};
    });
}

function summary(entries, mode) {
    var shown = barSegments(entries, mode);
    var label = shown.map(function(entry) { return entry.tag + " " + entry.text; }).join("  ·  ");
    return label + (entries.length > shown.length ? "  +" + (entries.length - shown.length) : "");
}

function durationText(minutes) {
    minutes = Math.max(0, Math.ceil(minutes));
    if (minutes < 60) return qsTr("%1m").arg(minutes);
    if (minutes < 1440) return qsTr("%1h %2m").arg(Math.floor(minutes / 60)).arg(minutes % 60);
    return qsTr("%1d %2h").arg(Math.floor(minutes / 1440)).arg(Math.floor(minutes % 1440 / 60));
}

// Window names shipped in provider metadata (`sessionLabel`, `weeklyLabel`, ...).
function windowLabel(label) {
    if (!label) return "";
    var known = {"Session": qsTr("Session"), "Weekly": qsTr("Weekly"), "5-hour": qsTr("5-hour"),
        "Monthly": qsTr("Monthly"), "Credits": qsTr("Credits"), "Balance": qsTr("Balance"), "Spend": qsTr("Spend"),
        "Usage": qsTr("Usage"), "Requests": qsTr("Requests"), "Quota": qsTr("Quota"), "Budget": qsTr("Budget"),
        "Tokens": qsTr("Tokens"), "Weekly quota": qsTr("Weekly quota"), "Plan": qsTr("Plan")};
    return known[label] || label;
}

// Mirrors the CLI pace summary (CLIRenderer.paceSummary) so it can be localized.
function paceText(pace, key) {
    var stage = String(pace.stage || "");
    var delta = Math.round(Math.abs(number(pace.deltaPercent) || 0));
    var parts = [stage === "onTrack" ? qsTr("On pace") :
        /ahead/i.test(stage) ? qsTr("%1% in deficit").arg(delta) : qsTr("%1% in reserve").arg(delta)];
    if (number(pace.expectedUsedPercent) !== null)
        parts.push(qsTr("Expected %1% used").arg(Math.round(pace.expectedUsedPercent)));
    var eta = number(pace.etaSeconds);
    if (pace.willLastToReset === true) parts.push(qsTr("Lasts until reset"));
    else if (eta !== null) {
        var session = key === "primary";
        parts.push(eta < 60 ? (session ? qsTr("Projected empty now") : qsTr("Runs out now")) :
            (session ? qsTr("Projected empty in %1") : qsTr("Runs out in %1")).arg(durationText(eta / 60)));
    }
    return parts.join(" | ");
}

// Status pages report incidents in English; show the localized severity instead.
function statusText(indicator) {
    return {minor: qsTr("Partial outage"), major: qsTr("Major outage"), critical: qsTr("Critical issue"),
        maintenance: qsTr("Under maintenance")}[indicator] || "";
}

function resetLabel(value, now) {
    var timestamp = Date.parse(value);
    if (!isFinite(timestamp)) return qsTr("Reset time unavailable");
    var minutes = Math.ceil((timestamp - now) / 60000);
    if (minutes <= 0) return qsTr("Reset due · refresh to update");
    return qsTr("Resets in %1").arg(durationText(minutes));
}

function providerName(id) {
    var names = {codex: "Codex", claude: "Claude", copilot: "GitHub Copilot", gemini: "Gemini",
        cursor: "Cursor", antigravity: "Antigravity", openrouter: "OpenRouter", kiro: "Kiro"};
    return names[id] || (id ? id.charAt(0).toUpperCase() + id.slice(1) : qsTr("Unknown provider"));
}

// Brand colors shipped by the macOS app (`ProviderDescriptor.branding.color`).
function providerColor(id, fallback) {
    var colors = {codex: "#49a3b0", claude: "#cc7c5e", copilot: "#a855f7", gemini: "#ab87ea",
        cursor: "#f54e00", antigravity: "#60ba7e", kiro: "#9046ff"};
    return colors[id] || fallback;
}

function quotaValue(remaining, mode) { return mode === "used" ? 100 - remaining : remaining; }

function resetText(timestamp, now, mode, remaining) {
    var date = new Date(timestamp);
    if (!timestamp || !isFinite(date.getTime())) return qsTr("Reset time unavailable");
    var minutes = Math.ceil((date.getTime() - now) / 60000);
    // An untouched 100% window often reports a past reset timestamp until the next request starts a new window.
    if (remaining !== undefined && remaining !== null && remaining >= 100 && minutes <= 0) return "";
    var absolute = date.toLocaleString();
    if (mode === "absolute") return qsTr("Resets %1").arg(absolute);
    if (mode === "both") return resetLabel(timestamp, now) + " · " + absolute;
    return resetLabel(timestamp, now);
}

// Group Antigravity quota pools by model family (Gemini, then Claude/GPT, then others) with shorter
// cadences (e.g. 5-hour) before longer cadences (e.g. weekly) for visual display, without altering
// entry.windows[0] used by the tray summary.
function displayWindows(entry) {
    var list = entry && entry.windows;
    if (!list || typeof list.length !== "number") return [];
    if (entry.provider !== "antigravity" || list.length <= 1) return list;
    function familyRank(win) {
        var key = String(win.key || "").toLowerCase();
        var label = String(win.label || "").toLowerCase();
        if (key.indexOf("gemini") >= 0 || label.indexOf("gemini") >= 0) return 0;
        if (key.indexOf("3p") >= 0 || key.indexOf("claude") >= 0 ||
            label.indexOf("claude") >= 0 || label.indexOf("gpt") >= 0) return 1;
        return 2;
    }
    var items = [];
    for (var i = 0; i < list.length; ++i) items.push({w: list[i], i: i});
    return items.sort(function(a, b) {
        var fa = familyRank(a.w), fb = familyRank(b.w);
        if (fa !== fb) return fa - fb;
        var ma = a.w.minutes !== null && a.w.minutes !== undefined ? a.w.minutes : 1e9;
        var mb = b.w.minutes !== null && b.w.minutes !== undefined ? b.w.minutes : 1e9;
        if (ma !== mb) return ma - mb;
        return a.i - b.i;
    }).map(function(item) { return item.w; });
}

// Short cadence label for tight spaces (the taskbar widget). Antigravity names its pools after the
// model family ("Gemini 5-hour"); show the cadence through cadenceLabel instead, exactly as rows()
// labels other providers' windows ("5 hour", "Weekly").
function compactWindowLabel(entry, win) {
    var label = String(win && win.label || "");
    if (!entry || entry.provider !== "antigravity") return label;
    if (win && win.minutes > 0) return cadenceLabel(win.minutes);
    // Per-model pools often omit their cadence; read it from the title.
    var rest = label.replace(/^(gemini|claude\s*\/\s*gpt|claude|gpt)\b[\s:·-]*/i, "").trim();
    if (/^week/i.test(rest)) return cadenceLabel(10080);
    if (/^(5[\s-]?h|five)/i.test(rest)) return cadenceLabel(300);
    if (/^session/i.test(rest)) return windowLabel("Session");
    // No cadence to show (e.g. a per-model lane such as "Gemini 3 Pro"): the model name is the label.
    return label;
}

function formatExtraAmount(amount, currency) {
    if (currency && currency !== "USD") return Number(amount).toFixed(2) + " " + currency;
    return money(amount);
}

function extraUsageText(extra, remainingLabel) {
    if (!extra) return "";
    var cur = extra.currency || "USD";
    var text = "";
    if (extra.balance !== null && extra.balance !== undefined) {
        var formatted = formatExtraAmount(extra.balance, cur);
        text = remainingLabel ? remainingLabel.arg(formatted) : formatted;
    } else if (extra.used !== null && extra.used !== undefined && extra.limit !== null && extra.limit !== undefined) {
        text = formatExtraAmount(extra.used, cur) + " / " + formatExtraAmount(extra.limit, cur);
    } else if (extra.used !== null && extra.used !== undefined) {
        text = formatExtraAmount(extra.used, cur);
    }
    if (text && extra.period) text += " · " + extra.period;
    return text;
}
