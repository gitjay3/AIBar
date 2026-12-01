import QtQuick
import QtQuick.Controls
import QtTest
import "../../qml" as Desktop

TestCase {
    id: testCase
    name: "SettingsWindow"
    when: windowShown

    QtObject {
        id: desktop
        property var settings
        property var providers
        property var entries: []
        property bool busy: false
        property bool launchAtLogin: false
        property string configError: ""
        property var accountStatus: ({})
        property var savedCredentials: ({})
        property string accountResult: "missingCli"
        property var savedCalls: []

        function accountAction(provider, action) {
            var status = Object.assign({}, accountStatus);
            status[provider] = {action: action, result: accountResult};
            accountStatus = status;
            return accountResult === "started";
        }

        function saveProviderCredential(provider, kind, value) {
            savedCalls = savedCalls.concat([{provider: provider, kind: kind, value: value}]);
            var creds = Object.assign({}, savedCredentials);
            var existing = Object.assign({hasApiKey: false, hasCookie: false}, creds[provider] || {});
            if (kind === "apiKey") existing.hasApiKey = true;
            if (kind === "cookie") existing.hasCookie = true;
            creds[provider] = existing;
            savedCredentials = creds;
            var status = Object.assign({}, accountStatus);
            status[provider] = {action: kind, result: "saved"};
            accountStatus = status;
            return true;
        }

        function clearProviderCredential(provider, kind) {
            var creds = Object.assign({}, savedCredentials);
            var existing = Object.assign({hasApiKey: false, hasCookie: false}, creds[provider] || {});
            if (kind === "apiKey") existing.hasApiKey = false;
            if (kind === "cookie") existing.hasCookie = false;
            creds[provider] = existing;
            savedCredentials = creds;
            var status = Object.assign({}, accountStatus);
            status[provider] = {action: kind, result: "cleared"};
            accountStatus = status;
            return true;
        }

        function refresh() {}

        function saveSettings(changes) {
            settings = Object.assign({}, settings, changes);
            return true;
        }
    }

    Component { id: settingsComponent; Desktop.SettingsWindow {} }

    function init() {
        desktop.settings = {provider: "codex", providerOrder: [], language: "system",
            refreshSeconds: 300, source: "auto", notifications: false, warningColors: true,
            notifyThreshold: 10, executable: ""};
        desktop.providers = [
            {provider: "codex", displayName: "Codex", supportsApiKey: false, supportsCookie: true, envVars: [], sourceModes: ["auto", "cli"], setupHint: ""},
            {provider: "claude", displayName: "Claude", supportsApiKey: false, supportsCookie: true, envVars: [], sourceModes: ["auto", "cli"], setupHint: ""},
            {provider: "openai", displayName: "OpenAI", supportsApiKey: true, supportsCookie: false, envVars: ["OPENAI_ADMIN_KEY"], sourceModes: ["auto", "api"], setupHint: "Use an Admin API key."}
        ];
        desktop.entries = [];
        desktop.busy = false;
        desktop.accountStatus = {};
        desktop.savedCredentials = {};
        desktop.savedCalls = [];
        desktop.accountResult = "missingCli";
    }

    function pushButtons(item, found) {
        if (item instanceof Button && !(item instanceof ToolButton) && item.visible)
            found.push(item);
        for (var child of item.children)
            pushButtons(child, found);
        return found;
    }

    function buttonByText(item, label) {
        var buttons = pushButtons(item, []);
        for (var i = 0; i < buttons.length; ++i) {
            if (buttons[i].text === label) return buttons[i];
        }
        return null;
    }

    function firstTextField(item) {
        if (item instanceof TextField && item.visible)
            return item;
        for (var child of item.children) {
            var found = firstTextField(child);
            if (found) return found;
        }
        return null;
    }

    function providerRow(item, providerId) {
        if (item.providerId === providerId)
            return item;
        for (var child of item.children) {
            var found = providerRow(child, providerId);
            if (found)
                return found;
        }
        return null;
    }

    function providerSwitch(item, providerId) {
        if (item.providerId === providerId)
            return firstSwitch(item);
        for (var child of item.children) {
            var found = providerSwitch(child, providerId);
            if (found)
                return found;
        }
        return null;
    }

    function firstSwitch(item) {
        if (item instanceof Switch)
            return item;
        for (var child of item.children) {
            var found = firstSwitch(child);
            if (found)
                return found;
        }
        return null;
    }

    function test_navigationAdaptsWithoutChangingThePane() {
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 4});
        verify(view);
        var selector = findChild(view.contentItem, "settingsPaneSelector");
        verify(selector);
        view.width = 420;
        tryCompare(selector, "visible", true);
        compare(selector.currentIndex, 4);
        view.width = 740;
        tryCompare(selector, "visible", false);
        compare(view.pane, 4);
    }

    function test_providerSwitchesPersist() {
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1});
        verify(view);
        var codex = providerSwitch(view.contentItem, "codex");
        var claude = providerSwitch(view.contentItem, "claude");
        verify(codex && claude);
        verify(codex.checked && !codex.enabled);
        verify(!claude.checked && claude.enabled);
        mouseClick(claude);
        compare(desktop.settings.provider, "custom");
        compare(desktop.settings.providerOrder, ["codex", "claude"]);

        codex = providerSwitch(view.contentItem, "codex");
        claude = providerSwitch(view.contentItem, "claude");
        verify(codex.checked && codex.enabled && claude.checked && claude.enabled);
        waitForRendering(view.contentItem);
        mouseClick(codex);
        compare(desktop.settings.provider, "claude");
        compare(desktop.settings.providerOrder, []);
        claude = providerSwitch(view.contentItem, "claude");
        verify(claude.checked && !claude.enabled);
        codex = providerSwitch(view.contentItem, "codex");
        tryVerify(function() {
            return claude.mapToItem(view.contentItem, 0, 0).y < codex.mapToItem(view.contentItem, 0, 0).y;
        });
    }

    function test_switchClickSurvivesCatalogUpdate() {
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1});
        verify(view);
        var claude = providerSwitch(view.contentItem, "claude");
        verify(claude);
        mousePress(claude);
        verify(claude.pressed);
        desktop.providers = desktop.providers.concat({provider: "gemini", displayName: "Gemini"});
        var updatedClaude = providerSwitch(view.contentItem, "claude");
        verify(updatedClaude);
        mouseRelease(updatedClaude);
        compare(desktop.settings.provider, "custom");
        compare(desktop.settings.providerOrder, ["codex", "claude"]);
    }

    function test_accountFeedbackStaysInItsRow() {
        desktop.settings = Object.assign({}, desktop.settings, {provider: "custom", providerOrder: ["codex", "claude"]});
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1});
        verify(view);
        var codex = providerRow(view.contentItem, "codex");
        var claude = providerRow(view.contentItem, "claude");
        verify(codex && claude);
        compare(codex.feedbackText, "");
        compare(codex.descriptionColor, view.secondaryText);

        // A missing CLI is reported inside the enabled provider card, not at the top of the page.
        var signInBtn = buttonByText(codex, "Sign in…");
        verify(signInBtn);
        signInBtn.clicked();
        verify(codex.feedbackText.indexOf("Codex CLI") >= 0);
        compare(codex.descriptionColor, view.errorColor);
        compare(claude.feedbackText, "");
        compare(desktop.configError, "");

        desktop.accountResult = "started";
        signInBtn.clicked();
        compare(codex.feedbackText, "Continue signing in in the terminal window.");
        compare(codex.descriptionColor, view.secondaryText);
    }

    function test_enabledProviderShowsConnectionStatusAndApiKeyControls() {
        desktop.settings = Object.assign({}, desktop.settings, {provider: "openai", providerOrder: []});
        desktop.entries = [{provider: "openai", failed: false, plan: "Org", accountLabel: "", source: "api", windows: []}];
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1});
        verify(view);
        var openai = providerRow(view.contentItem, "openai");
        verify(openai);
        compare(openai.conn.state, "ok");
        verify(openai.conn.text.indexOf("Connected") >= 0);

        var field = firstTextField(openai);
        var saveBtn = buttonByText(openai, "Save");
        verify(field && saveBtn);
        field.text = "sk-test-123";
        saveBtn.clicked();
        compare(desktop.savedCalls.length, 1);
        compare(desktop.savedCalls[0].provider, "openai");
        compare(desktop.savedCalls[0].kind, "apiKey");
        compare(desktop.savedCalls[0].value, "sk-test-123");
        verify(desktop.savedCredentials.openai.hasApiKey);
        compare(openai.feedbackText, "Saved. Refreshing usage…");
        compare(openai.descriptionColor, view.okColor);
    }

    function test_providerSearchFiltersInactiveProviders() {
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1});
        verify(view);
        verify(providerRow(view.contentItem, "claude"));
        verify(providerRow(view.contentItem, "openai"));
        view.providerSearch = "open";
        tryVerify(function() {
            return providerRow(view.contentItem, "claude") === null && providerRow(view.contentItem, "openai") !== null;
        });
    }

    function test_lastShownProviderExplainsWhyItIsLocked() {
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1});
        verify(view);
        var codex = providerRow(view.contentItem, "codex");
        verify(codex);
        verify(!providerSwitch(view.contentItem, "codex").enabled);
        compare(codex.description, "Always shown: at least one provider stays on");
        verify(providerRow(view.contentItem, "claude").description.indexOf("Hidden") === 0);
    }

    function firstComboBox(item) {
        if (item instanceof ComboBox && item.objectName !== "settingsPaneSelector")
            return item;
        for (var child of item.children) {
            var found = firstComboBox(child);
            if (found)
                return found;
        }
        return null;
    }

    function test_choiceBoxPreservesSelectionWhenModelChanges() {
        desktop.settings = Object.assign({}, desktop.settings, {language: "ko"});
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 0});
        verify(view);
        var box = firstComboBox(view.contentItem);
        verify(box);
        compare(box.currentIndex, 2);
        // Replacing the labels array mimics engine.retranslate() during a language switch.
        box.labels = ["시스템 기본값", "English", "한국어"];
        compare(box.currentIndex, 2);
    }
}
