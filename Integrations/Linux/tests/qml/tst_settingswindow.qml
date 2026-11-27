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
}
