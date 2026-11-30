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
        property bool launchAtLogin: false
        property string configError: ""
        property var accountStatus: ({})
        property string accountResult: "missingCli"

        function accountAction(provider, action) {
            var status = Object.assign({}, accountStatus);
            status[provider] = {action: action, result: accountResult};
            accountStatus = status;
            return accountResult === "started";
        }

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
        desktop.providers = [{provider: "codex", displayName: "Codex"},
            {provider: "claude", displayName: "Claude"}];
        desktop.accountStatus = {};
        desktop.accountResult = "missingCli";
    }

    // Account rows share their titles with provider rows; only account rows hold plain push buttons.
    function pushButtons(item, found) {
        if (item instanceof Button && !(item instanceof ToolButton))
            found.push(item);
        for (var child of item.children)
            pushButtons(child, found);
        return found;
    }

    function accountRow(item, title) {
        if (item.title === title && item.descriptionColor !== undefined && pushButtons(item, []).length === 2)
            return item;
        for (var child of item.children) {
            var found = accountRow(child, title);
            if (found)
                return found;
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
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1});
        verify(view);
        var codex = accountRow(view.contentItem, "Codex");
        var claude = accountRow(view.contentItem, "Claude");
        verify(codex && claude);
        var claudeDefault = claude.description;
        compare(codex.descriptionColor, view.secondaryText);

        // A missing CLI is reported next to the button that was pressed, not at the top of the page.
        pushButtons(codex, [])[0].clicked();
        verify(codex.description.indexOf("Codex CLI") >= 0);
        compare(codex.descriptionColor, view.errorColor);
        compare(claude.description, claudeDefault);
        compare(desktop.configError, "");

        desktop.accountResult = "started";
        pushButtons(codex, [])[0].clicked();
        compare(codex.description, "Continue signing in in the terminal window.");
        compare(codex.descriptionColor, view.secondaryText);
    }

    function test_lastShownProviderExplainsWhyItIsLocked() {
        var view = createTemporaryObject(settingsComponent, testCase, {visible: true, pane: 1});
        verify(view);
        var codex = providerRow(view.contentItem, "codex");
        verify(codex);
        verify(!providerSwitch(view.contentItem, "codex").enabled);
        compare(codex.description, "Always shown: at least one provider stays on");
        compare(providerRow(view.contentItem, "claude").description, "Hidden");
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
