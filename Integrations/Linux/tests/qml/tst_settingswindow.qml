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
        property string copiedText: ""
        property string openedUrl: ""
        property string cancelledProvider: ""

        function accountAction(provider, action) {
            var status = Object.assign({}, accountStatus);
            if (provider === "copilot" && action === "login") {
                status[provider] = {action: action, result: "deviceCode", userCode: "ABCD-1234",
                    verificationUri: "https://github.com/login/device"};
            } else if (provider === "openrouter" && action === "login") {
                status[provider] = {action: action, result: "oauthPending",
                    verificationUri: "https://openrouter.ai/auth?code_challenge=test"};
            } else {
                status[provider] = {action: action, result: accountResult};
            }
            accountStatus = status;
            return true;
        }

        function cancelAccountAction(provider) {
            cancelledProvider = provider;
            var status = Object.assign({}, accountStatus);
            status[provider] = {action: "login", result: "cancelled"};
            accountStatus = status;
        }

        function copyText(text) { copiedText = text; }
        function openExternalUrl(url) { openedUrl = url; }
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
            {provider: "codex", displayName: "Codex", supportsApiKey: false, envVars: [], sourceModes: ["auto", "cli"], setupHint: ""},
            {provider: "openai", displayName: "OpenAI", supportsApiKey: true, envVars: ["OPENAI_ADMIN_KEY"], sourceModes: ["auto", "api"], setupHint: ""},
            {provider: "claude", displayName: "Claude", supportsApiKey: false, envVars: [], sourceModes: ["auto", "cli"], setupHint: ""},
            {provider: "copilot", displayName: "GitHub Copilot", supportsApiKey: false, envVars: [], sourceModes: ["auto", "oauth"], setupHint: ""},
            {provider: "openrouter", displayName: "OpenRouter", supportsApiKey: true, envVars: [], sourceModes: ["auto", "api"], setupHint: ""}
        ];
        desktop.entries = [];
        desktop.busy = false;
        desktop.accountStatus = {};
        desktop.savedCredentials = {};
        desktop.copiedText = "";
        desktop.openedUrl = "";
        desktop.cancelledProvider = "";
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

    function scrollToProviderControl(control) {
        var viewport = control.parent;
        while (viewport && !(viewport instanceof Flickable))
            viewport = viewport.parent;
        verify(viewport);
        tryVerify(function() { return viewport.height > 0 && control.height > 0; });
        var center = control.mapToItem(viewport.contentItem, 0, control.height / 2).y;
        viewport.contentY = Math.max(0, Math.min(center - viewport.height / 2, viewport.contentHeight - viewport.height));
    }

    function test_providerSwitchesPersist() {
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1});
        verify(view);
        var codex = providerSwitch(view.contentItem, "codex");
        var claude = providerSwitch(view.contentItem, "claude");
        verify(codex && claude);
        verify(codex.checked && !codex.enabled);
        verify(!claude.checked && claude.enabled);
        scrollToProviderControl(claude);
        mouseClick(claude);
        compare(desktop.settings.provider, "custom");
        compare(desktop.settings.providerOrder, ["codex", "claude"]);

        codex = providerSwitch(view.contentItem, "codex");
        claude = providerSwitch(view.contentItem, "claude");
        verify(codex.checked && codex.enabled && claude.checked && claude.enabled);
        scrollToProviderControl(codex);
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
        scrollToProviderControl(claude);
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

        // Feedback is reported inside the enabled provider card, not at the top of the page.
        var signInBtn = buttonByText(codex, "Sign in with ChatGPT…");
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

    function test_signOutButtonHiddenWhenSignedOutAndShownWhenLinked() {
        desktop.settings = Object.assign({}, desktop.settings, {provider: "custom", providerOrder: ["codex", "claude", "openrouter"]});
        desktop.entries = [];
        desktop.savedCredentials = {};
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1});
        verify(view);
        var codex = providerRow(view.contentItem, "codex");
        var claude = providerRow(view.contentItem, "claude");
        var openrouter = providerRow(view.contentItem, "openrouter");
        verify(codex && claude && openrouter);
        verify(buttonByText(codex, "Sign in with ChatGPT…"));
        verify(buttonByText(claude, "Sign in with Claude…"));
        verify(buttonByText(openrouter, "Sign in with OpenRouter…"));

        // Sign out must not be visible or actionable when not signed in.
        compare(buttonByText(codex, "Sign out…"), null);
        compare(buttonByText(claude, "Sign out…"), null);
        compare(buttonByText(openrouter, "Sign out…"), null);

        // Once a local session or active connection exists, Sign out becomes visible and Sign in switches to Switch account.
        desktop.savedCredentials = {codex: {hasSession: true}};
        verify(buttonByText(codex, "Sign out…"));
        verify(buttonByText(codex, "Switch account…"));
        compare(buttonByText(codex, "Sign in with ChatGPT…"), null);
        compare(buttonByText(claude, "Sign out…"), null);

        // When a signed-in provider reports an error, the primary button prompts to sign in again.
        desktop.entries = [
            {provider: "codex", failed: true, error: "Session expired", windows: []},
            {provider: "claude", failed: false, plan: "Pro", accountLabel: "", source: "oauth", windows: []}
        ];
        verify(buttonByText(codex, "Sign in again…"));
        verify(buttonByText(codex, "Sign out…"));
        verify(buttonByText(claude, "Switch account…"));
        verify(buttonByText(claude, "Sign out…"));
        compare(buttonByText(openrouter, "Sign out…"), null);
    }

    function test_oauthDeviceFlowAndPkceSignInWithoutPasteInputs() {
        desktop.settings = Object.assign({}, desktop.settings, {provider: "custom", providerOrder: ["copilot", "openrouter"]});
        desktop.entries = [{provider: "copilot", failed: false, plan: "Pro", accountLabel: "", source: "oauth", windows: []}];
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1});
        verify(view);
        var copilot = providerRow(view.contentItem, "copilot");
        var openrouter = providerRow(view.contentItem, "openrouter");
        verify(copilot && openrouter);
        // No raw paste inputs in active provider cards.
        compare(firstTextField(copilot), null);
        compare(firstTextField(openrouter), null);
        compare(copilot.conn.state, "ok");
        verify(copilot.conn.text.indexOf("Connected") >= 0);

        var ghBtn = buttonByText(copilot, "Switch account…");
        verify(ghBtn);
        ghBtn.clicked();
        var copyBtn = buttonByText(copilot, "Copy code");
        var openBtn = buttonByText(copilot, "Open browser");
        var cancelBtn = buttonByText(copilot, "Cancel");
        verify(copyBtn && openBtn && cancelBtn);
        copyBtn.clicked();
        compare(desktop.copiedText, "ABCD-1234");
        openBtn.clicked();
        compare(desktop.openedUrl, "https://github.com/login/device");
        cancelBtn.clicked();
        compare(desktop.cancelledProvider, "copilot");
        compare(copilot.feedbackText, "Sign-in cancelled.");

        var orBtn = buttonByText(openrouter, "Sign in with OpenRouter…");
        verify(orBtn);
        orBtn.clicked();
        compare(openrouter.feedbackText, "Continue signing in in your browser.");
        verify(buttonByText(openrouter, "Open browser"));
    }

    function test_oauthProvidersSortBeforeOtherInactiveProviders() {
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1, includeAdvancedProviders: true});
        verify(view);
        compare(view.availableProviderRows[0].provider, "claude");
        compare(view.availableProviderRows[1].provider, "copilot");
        compare(view.availableProviderRows[2].provider, "openrouter");
        compare(view.availableProviderRows[3].provider, "openai");
    }

    function test_providerSearchFiltersInactiveProviders() {
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1, includeAdvancedProviders: true});
        verify(view);
        verify(providerRow(view.contentItem, "claude"));
        verify(providerRow(view.contentItem, "openai"));
        view.providerSearch = "open";
        tryVerify(function() {
            return providerRow(view.contentItem, "claude") === null && providerRow(view.contentItem, "openai") !== null;
        });
    }

    function test_windowsAdvancedFilterKeepsExistingProvidersManageable() {
        if (Qt.platform.os !== "windows") skip("Windows provider list");
        desktop.providers = desktop.providers.concat([
            {provider: "antigravity", displayName: "Antigravity", sourceModes: ["auto", "cli"]},
            {provider: "jetbrains", displayName: "JetBrains AI", sourceModes: ["auto", "cli"]},
            {provider: "coderabbit", displayName: "CodeRabbit", sourceModes: ["auto", "cli"]},
            {provider: "poe", displayName: "Poe", supportsApiKey: true, sourceModes: ["auto", "api"]},
            {provider: "deepseek", displayName: "DeepSeek", sourceModes: ["auto", "api"]},
            {provider: "kiro", displayName: "Kiro", sourceModes: ["auto", "cli"]},
            {provider: "vertexai", displayName: "Vertex AI", sourceModes: ["auto", "oauth"]},
            {provider: "codebuff", displayName: "Codebuff", supportsApiKey: true, sourceModes: ["api"]},
            {provider: "azureopenai", displayName: "Azure OpenAI", supportsApiKey: true, sourceModes: ["api"]},
            {provider: "manus", displayName: "Manus", sourceModes: ["auto", "web"]}
        ]);
        desktop.settings = Object.assign({}, desktop.settings, {provider: "custom", providerOrder: ["codex", "kiro"]});
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1});
        verify(view);
        var standard = ["claude", "copilot", "openrouter", "antigravity", "jetbrains", "coderabbit"];
        compare(view.availableProviderRows.map(function(row) { return row.provider; }), standard);
        verify(providerRow(view.contentItem, "kiro"));
        var toggle = findChild(view.contentItem, "includeAdvancedProvidersCheckBox");
        verify(toggle && toggle.visible && !toggle.checked);
        toggle.click();
        tryCompare(toggle, "checked", true);
        var withAdvanced = view.availableProviderRows.map(function(row) { return row.provider; });
        compare(withAdvanced.slice(0, standard.length), standard);
        compare(withAdvanced.slice(standard.length).sort(), ["deepseek", "openai", "poe"]);
        view.providerSearch = "deepseek";
        compare(view.availableProviderRows.map(function(row) { return row.provider; }), ["deepseek"]);
        view.providerSearch = "openai";
        compare(view.availableProviderRows.map(function(row) { return row.provider; }), ["openai"]);
        view.setProviderEnabled("kiro", false);
        view.providerSearch = "kiro";
        compare(view.availableProviderRows.length, 0);
    }

    function test_windowsGeminiCanAddAntigravity() {
        if (Qt.platform.os !== "windows") skip("Windows Gemini setup");
        desktop.settings = Object.assign({}, desktop.settings, {provider: "gemini"});
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1});
        verify(view);
        var gemini = providerRow(view.contentItem, "gemini");
        verify(gemini);
        verify(buttonByText(gemini, "Install Gemini CLI…"));
        var add = buttonByText(gemini, "Add Antigravity");
        verify(add);
        add.clicked();
        compare(desktop.settings.providerOrder, ["gemini", "antigravity"]);
        verify(!buttonByText(gemini, "Add Antigravity"));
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
