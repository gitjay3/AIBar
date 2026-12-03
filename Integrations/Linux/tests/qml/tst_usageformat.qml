import QtQuick
import QtTest
import "../../Shared/Usage.js" as Usage

TestCase {
    name: "UsageFormat"
    function test_tokenGrouping_data() {
        return [
            {tag: "billions", value: 2992687053, expected: "2,992,687,053"},
            {tag: "input", value: 2979214406, expected: "2,979,214,406"},
            {tag: "output", value: 13472647, expected: "13,472,647"},
            {tag: "small", value: 999, expected: "999"},
            {tag: "boundary", value: 1000, expected: "1,000"},
            {tag: "rounding", value: 999.6, expected: "1,000"},
            {tag: "zero", value: 0, expected: "0"},
            {tag: "missing", value: null, expected: "—"}
        ];
    }
    function test_tokenGrouping(data) {
        compare(Usage.count(data.value), data.expected);
    }

    function test_providerFailureUsesSafeGuidance_data() {
        return [
            {tag: "missing CLI", error: {kind: "provider", code: 2},
                expected: "The provider CLI was not found. Install it and try again."},
            {tag: "timeout", error: {kind: "provider", code: 4},
                expected: "The usage request timed out. Check your connection and refresh."},
            {tag: "rate limit", error: {kind: "provider", code: 3, reason: "rateLimited"},
                expected: "The provider is limiting usage requests. Wait a few minutes before refreshing."},
            {tag: "configuration", error: {kind: "config", code: 1},
                expected: "CodexBar could not load its CLI configuration."},
            {tag: "source", error: {kind: "args", code: 64},
                expected: "Check the provider and data source in Settings, then refresh."}
        ];
    }

    function test_providerFailureUsesSafeGuidance(data) {
        data.error.message = "Synthetic private details for private@example.invalid";
        var result = Usage.rows(JSON.stringify([{provider: "claude", error: data.error}]), false)[0];
        verify(result.failed);
        compare(result.error, data.expected);
    }

    function test_cadenceLabelFormatsWholeDaysHoursAndMinutes() {
        compare(Usage.cadenceLabel(10080), "Weekly");
        compare(Usage.cadenceLabel(43140), "30 day");
        compare(Usage.cadenceLabel(300), "5 hour");
        compare(Usage.cadenceLabel(30), "30 min");
        compare(Usage.cadenceLabel(0), "");
    }

    function test_compactWindowLabelDropsAntigravityModelFamily() {
        const ag = {provider: "antigravity"};
        compare(Usage.compactWindowLabel(ag, {label: "Gemini 5-hour", minutes: null}), "5 hour");
        compare(Usage.compactWindowLabel(ag, {label: "Gemini weekly", minutes: null}), "Weekly");
        compare(Usage.compactWindowLabel(ag, {label: "Claude/GPT weekly", minutes: null}), "Weekly");
        compare(Usage.compactWindowLabel(ag, {label: "Gemini anything", minutes: 10080}), "Weekly");
        compare(Usage.compactWindowLabel(ag, {label: "Gemini 3 Pro", minutes: null}), "Gemini 3 Pro");
        compare(Usage.compactWindowLabel({provider: "codex"}, {label: "Session", minutes: 300}), "Session");
    }
}
