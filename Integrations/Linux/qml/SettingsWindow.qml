import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../Shared/Usage.js" as Usage

// Settings apply immediately. The pane selector and wider controls reflow in narrow windows.
ApplicationWindow {
    id: window
    readonly property bool isWindows: Qt.platform.os === "windows"
    readonly property string appName: isWindows ? "AIBar" : "CodexBar"
    title: qsTr("Settings")
    width: 760; height: 560
    minimumWidth: 360; minimumHeight: 300
    readonly property bool compactNavigation: width < 680
    readonly property var s: desktop.settings
    property int pane: 0
    readonly property var panes: [qsTr("General"), qsTr("Providers"), qsTr("Notifications"), qsTr("Display"), qsTr("Advanced"), qsTr("About")]

    SystemPalette { id: palette }
    readonly property color secondaryText: Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.65)
    readonly property color cardColor: Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.05)
    readonly property color dividerColor: Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.1)
    readonly property color okColor: "#2ea043"
    readonly property color errorColor: "#d9534f"
    property string providerSearch: ""

    function save(changes) { desktop.saveSettings(changes); }

    // Displayed providers, in order. "both"/"custom" become an explicit ordered list.
    readonly property var enabledProviders: {
        if (s.provider === "custom") return s.providerOrder;
        if (s.provider === "both") return ["codex", "claude"];
        if (s.provider === "enabled" || s.provider === "all") return ["codex", "claude"];
        return [s.provider];
    }
    function saveProviders(list) {
        if (!list.length) return;
        save(list.length === 1 ? {provider: list[0], providerOrder: []} : {provider: "custom", providerOrder: list});
    }
    readonly property var providerCatalogById: {
        var byId = {};
        (desktop.providers || []).forEach(function(p) { byId[p.provider] = p; });
        return byId;
    }
    function providerMeta(id) {
        return providerCatalogById[id] || {
            provider: id,
            displayName: Usage.providerName(id),
            supportsApiKey: false,
            supportsCookie: false,
            envVars: [],
            sourceModes: [],
            setupHint: ""
        };
    }
    // Enabled providers first, in display order.
    readonly property var enabledProviderRows: enabledProviders.map(function(id) { return providerMeta(id); })
    // Inactive providers filtered by the search query.
    readonly property var availableProviderRows: {
        var query = providerSearch.trim().toLowerCase();
        return (desktop.providers || []).filter(function(p) {
            if (enabledProviders.indexOf(p.provider) >= 0) return false;
            if (!query) return true;
            return p.provider.toLowerCase().indexOf(query) >= 0 ||
                String(p.displayName || "").toLowerCase().indexOf(query) >= 0;
        });
    }
    function providerEntry(id) {
        var list = desktop.entries || [];
        for (var i = 0; i < list.length; ++i) {
            if (list[i].provider === id) return list[i];
        }
        return null;
    }
    function savedCredential(id) {
        var map = desktop.savedCredentials || {};
        return map[id] || {hasApiKey: false, hasCookie: false, hasTokenAccounts: false};
    }
    function supportsCliLogin(id) {
        return id === "codex" || id === "claude" || id === "copilot" || id === "gemini";
    }
    function supportsCliLogout(id) {
        return id === "codex" || id === "claude";
    }
    function providerCliName(id) {
        if (id === "codex") return "Codex CLI";
        if (id === "claude") return "Claude Code";
        if (id === "copilot") return "GitHub Copilot";
        if (id === "gemini") return "Gemini CLI";
        return Usage.providerName(id);
    }
    function connectionInfo(id) {
        var entry = providerEntry(id);
        if (!entry) {
            if (desktop.busy) return {state: "busy", text: qsTr("Checking connection…")};
            return {state: "idle", text: qsTr("Not checked yet")};
        }
        if (entry.failed) {
            return {state: "error", text: entry.error || qsTr("Not connected")};
        }
        var parts = [qsTr("Connected")];
        if (entry.plan) parts.push(entry.plan);
        if (entry.accountLabel) parts.push(entry.accountLabel);
        if (entry.source) parts.push(entry.source);
        return {state: "ok", text: parts.join(" · ")};
    }
    function authSummary(meta) {
        var tags = [];
        if (supportsCliLogin(meta.provider)) tags.push(qsTr("CLI login"));
        if (meta.supportsApiKey) tags.push(qsTr("API key"));
        if (meta.supportsCookie) tags.push(qsTr("Cookie"));
        return tags.join(" · ");
    }
    function setProviderEnabled(id, on) {
        var list = enabledProviders.filter(function(p) { return p !== id; });
        if (on) list.push(id);
        saveProviders(list);
    }
    function moveProvider(id, offset) {
        var list = enabledProviders.slice();
        var index = list.indexOf(id), target = index + offset;
        if (index < 0 || target < 0 || target >= list.length) return;
        list.splice(index, 1); list.splice(target, 0, id);
        saveProviders(list);
    }

    // Feedback for the last sign-in/out or credential save started from a provider's row.
    function accountState(provider) {
        return (desktop.accountStatus || {})[provider] || null;
    }
    function accountMessage(provider, cliName, fallback) {
        const state = accountState(provider);
        if (!state) return fallback;
        switch (state.result) {
        case "started":
            return state.action === "logout"
                ? qsTr("Continue signing out in the terminal window.")
                : qsTr("Continue signing in in the terminal window.");
        case "missingCli": return qsTr("Couldn't find %1. Install it, then try again.").arg(cliName);
        case "missingTerminal": return qsTr("Install xdg-terminal-exec to open the sign-in terminal.");
        case "saved": return qsTr("Saved. Refreshing usage…");
        case "saveFailed": return qsTr("Couldn't save credential.");
        case "cleared": return qsTr("Removed saved credential.");
        case "clearFailed": return qsTr("Couldn't remove credential.");
        case "emptyInput": return qsTr("Enter a value before saving.");
        default: return qsTr("Couldn't open the sign-in terminal.");
        }
    }
    function accountFailed(provider) {
        const state = accountState(provider);
        return !!state && ["started", "saved", "cleared"].indexOf(state.result) < 0;
    }
    function accountSucceeded(provider) {
        const state = accountState(provider);
        return !!state && (state.result === "saved" || state.result === "cleared");
    }

    onClosing: function(event) { event.accepted = false; hide(); }
    Shortcut { sequence: "Escape"; onActivated: window.hide() }

    GridLayout {
        anchors.fill: parent
        columns: window.compactNavigation ? 1 : 2
        columnSpacing: 0; rowSpacing: 0

        // Sidebar
        Rectangle {
            visible: !window.compactNavigation
            Layout.fillHeight: true
            Layout.preferredWidth: 190
            color: window.cardColor
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 2
                Label {
                    text: qsTr("Settings")
                    font.pixelSize: 20; font.weight: Font.DemiBold
                    Layout.leftMargin: 8; Layout.topMargin: 6; Layout.bottomMargin: 10
                }
                Repeater {
                    model: window.panes
                    ItemDelegate {
                        required property string modelData
                        required property int index
                        Layout.fillWidth: true
                        implicitHeight: 34
                        text: modelData
                        highlighted: window.pane === index
                        onClicked: window.pane = index
                        background: Rectangle {
                            radius: 6
                            color: parent.highlighted ? palette.highlight :
                                parent.hovered ? window.dividerColor : "transparent"
                        }
                        contentItem: Label {
                            text: parent.text
                            leftPadding: 8
                            verticalAlignment: Text.AlignVCenter
                            color: parent.highlighted ? palette.highlightedText : palette.windowText
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }

        ComboBox {
            objectName: "settingsPaneSelector"
            visible: window.compactNavigation
            Layout.fillWidth: true
            Layout.leftMargin: 16; Layout.rightMargin: 16; Layout.topMargin: 12
            Accessible.name: qsTr("Settings")
            model: window.panes
            currentIndex: window.pane
            onModelChanged: currentIndex = Qt.binding(() => window.pane)
            onActivated: index => window.pane = index
        }

        // Content
        ScrollView {
            id: scroll
            Layout.fillWidth: true; Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true
            ColumnLayout {
                width: scroll.availableWidth
                spacing: 8

                Label {
                    visible: !window.compactNavigation
                    text: window.panes[window.pane]
                    font.pixelSize: 22; font.weight: Font.DemiBold
                    Layout.leftMargin: 28; Layout.topMargin: 22; Layout.bottomMargin: 8
                }
                Label {
                    visible: text !== ""
                    text: desktop.configError
                    color: window.errorColor
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true; Layout.leftMargin: 28; Layout.rightMargin: 28
                }

                // General
                Section {
                    visible: window.pane === 0
                    SettingRow {
                        title: qsTr("Language")
                        description: qsTr("Language of %1 windows and menus.").arg(window.appName)
                        ChoiceBox {
                            values: ["system", "en", "ko"]
                            // Language names stay in their own language so they can always be found.
                            labels: [qsTr("System default"), "English", "한국어"]
                            current: window.s.language
                            onPicked: value => window.save({language: value})
                        }
                    }
                    SettingRow {
                        title: qsTr("Start at login")
                        description: qsTr("Open %1 in the tray when you sign in.").arg(window.appName)
                        Switch {
                            checked: desktop.launchAtLogin
                            onToggled: { desktop.setLaunchAtLogin(checked); checked = Qt.binding(() => desktop.launchAtLogin); }
                        }
                    }
                    SettingRow {
                        title: qsTr("Refresh usage")
                        description: qsTr("How often usage is fetched in the background.")
                        ChoiceBox {
                            values: [60, 120, 300, 900, 1800]
                            labels: [qsTr("Every minute"), qsTr("Every 2 minutes"), qsTr("Every 5 minutes"), qsTr("Every 15 minutes"), qsTr("Every 30 minutes")]
                            current: window.s.refreshSeconds
                            onPicked: value => window.save({refreshSeconds: value})
                        }
                    }
                    SettingRow {
                        title: qsTr("Refresh when opened")
                        description: qsTr("Fetch fresh usage each time the dropdown opens.")
                        SettingSwitch { key: "refreshOnOpen" }
                    }
                    SettingRow {
                        title: qsTr("Service status")
                        description: qsTr("Show provider outages from their status pages.")
                        SettingSwitch { key: "showStatus" }
                    }
                    SettingRow {
                        title: qsTr("Local spending")
                        description: qsTr("Estimate cost from local session logs.")
                        SettingSwitch { key: "showCosts" }
                    }
                }

                // Providers: active providers with inline status & connection controls at the top,
                // then account options, then searchable inactive providers.
                RowLayout {
                    visible: window.pane === 1
                    Layout.fillWidth: true
                    Layout.leftMargin: 28; Layout.rightMargin: 28; Layout.topMargin: 2
                    Label {
                        text: qsTr("Enabled providers")
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }
                    Button {
                        text: desktop.busy ? qsTr("Refreshing…") : qsTr("Refresh now")
                        enabled: !desktop.busy
                        onClicked: desktop.refresh()
                    }
                }
                Section {
                    visible: window.pane === 1
                    ListModel {
                        id: enabledProviderModel
                        readonly property var rows: window.enabledProviderRows

                        function sync() {
                            for (let index = 0; index < rows.length; ++index) {
                                const row = rows[index];
                                let existing = index;
                                while (existing < count && get(existing).providerId !== row.provider)
                                    ++existing;
                                if (existing === count) {
                                    insert(index, {providerId: row.provider, displayName: row.displayName});
                                } else {
                                    if (existing !== index)
                                        move(existing, index, 1);
                                    if (get(index).displayName !== row.displayName)
                                        setProperty(index, "displayName", row.displayName);
                                }
                            }
                            if (count > rows.length)
                                remove(rows.length, count - rows.length);
                        }

                        onRowsChanged: sync()
                        Component.onCompleted: sync()
                    }
                    Repeater {
                        model: enabledProviderModel
                        Item {
                            id: activeRow
                            required property string providerId
                            required property string displayName
                            readonly property int slot: window.enabledProviders.indexOf(providerId)
                            readonly property bool onlyShown: slot >= 0 && window.enabledProviders.length === 1
                            readonly property var meta: window.providerMeta(providerId)
                            readonly property var conn: window.connectionInfo(providerId)
                            readonly property var cred: window.savedCredential(providerId)
                            readonly property bool hasCliLogin: window.supportsCliLogin(providerId)
                            readonly property bool hasCliLogout: window.supportsCliLogout(providerId)
                            readonly property bool showCookieInline: !!meta.supportsCookie && !hasCliLogin && !meta.supportsApiKey
                            property bool cookieExpanded: false
                            readonly property string title: displayName
                            readonly property string description: onlyShown
                                ? qsTr("Always shown: at least one provider stays on")
                                : qsTr("Shown #%1 in the dropdown").arg(slot + 1)
                            readonly property string feedbackText: window.accountMessage(
                                providerId, window.providerCliName(providerId), "")
                            readonly property color descriptionColor: window.accountFailed(providerId)
                                ? window.errorColor
                                : window.accountSucceeded(providerId) ? window.okColor : window.secondaryText

                            Layout.fillWidth: true
                            implicitHeight: activeCol.implicitHeight + 24

                            Rectangle {
                                anchors.top: parent.top; width: parent.width; height: 1
                                color: window.dividerColor
                                visible: activeRow.y > 0
                            }

                            ColumnLayout {
                                id: activeCol
                                anchors.left: parent.left; anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.leftMargin: 16; anchors.rightMargin: 14
                                anchors.topMargin: 12
                                spacing: 8

                                // Header row: icon, title, order hint, reorder buttons, switch
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 10
                                    Image {
                                        source: "image://provider-icon/" + activeRow.providerId + "?color=" + palette.windowText.toString().slice(1)
                                        visible: status === Image.Ready
                                        sourceSize: Qt.size(40, 40)
                                        Layout.preferredWidth: 20; Layout.preferredHeight: 20
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        spacing: 1
                                        Label {
                                            text: activeRow.displayName
                                            font.weight: Font.DemiBold
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                        }
                                        Label {
                                            text: activeRow.description
                                            color: window.secondaryText
                                            font.pixelSize: 11
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                        }
                                    }
                                    ToolButton {
                                        text: "↑"; enabled: activeRow.slot > 0
                                        implicitWidth: 30; implicitHeight: 28
                                        font.pixelSize: 13
                                        Accessible.name: qsTr("Move %1 up").arg(activeRow.displayName)
                                        onClicked: window.moveProvider(activeRow.providerId, -1)
                                        background: Rectangle {
                                            radius: 6
                                            color: parent.down ? window.dividerColor : parent.hovered ? window.cardColor : "transparent"
                                            border.color: parent.enabled ? window.dividerColor : "transparent"
                                            border.width: 1
                                        }
                                    }
                                    ToolButton {
                                        text: "↓"
                                        enabled: activeRow.slot >= 0 && activeRow.slot < window.enabledProviders.length - 1
                                        implicitWidth: 30; implicitHeight: 28
                                        font.pixelSize: 13
                                        Accessible.name: qsTr("Move %1 down").arg(activeRow.displayName)
                                        onClicked: window.moveProvider(activeRow.providerId, 1)
                                        background: Rectangle {
                                            radius: 6
                                            color: parent.down ? window.dividerColor : parent.hovered ? window.cardColor : "transparent"
                                            border.color: parent.enabled ? window.dividerColor : "transparent"
                                            border.width: 1
                                        }
                                    }
                                    Switch {
                                        checked: activeRow.slot >= 0
                                        enabled: !activeRow.onlyShown
                                        onToggled: {
                                            window.setProviderEnabled(activeRow.providerId, checked);
                                            checked = Qt.binding(() => activeRow.slot >= 0);
                                        }
                                    }
                                }

                                // Live connection status row
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Rectangle {
                                        width: 8; height: 8; radius: 4
                                        color: activeRow.conn.state === "ok" ? window.okColor
                                            : activeRow.conn.state === "error" ? window.errorColor : window.secondaryText
                                    }
                                    Label {
                                        Layout.fillWidth: true
                                        text: activeRow.conn.text
                                        color: activeRow.conn.state === "ok" ? window.okColor
                                            : activeRow.conn.state === "error" ? window.errorColor : window.secondaryText
                                        font.pixelSize: 12
                                        wrapMode: Text.Wrap
                                        textFormat: Text.PlainText
                                    }
                                    Label {
                                        visible: !!activeRow.cred.hasApiKey
                                        text: qsTr("API key saved")
                                        color: window.okColor
                                        font.pixelSize: 11
                                    }
                                    Label {
                                        visible: !!activeRow.cred.hasCookie
                                        text: qsTr("Cookie saved")
                                        color: window.okColor
                                        font.pixelSize: 11
                                    }
                                }

                                // CLI sign-in / sign-out buttons + optional manual cookie toggle
                                Flow {
                                    visible: activeRow.hasCliLogin || (!!activeRow.meta.supportsCookie && !activeRow.showCookieInline)
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Button {
                                        visible: activeRow.hasCliLogin
                                        text: qsTr("Sign in…")
                                        onClicked: desktop.accountAction(activeRow.providerId, "login")
                                    }
                                    Button {
                                        visible: activeRow.hasCliLogout
                                        text: qsTr("Sign out…")
                                        onClicked: { signOut.provider = activeRow.providerId; signOut.open(); }
                                    }
                                    Button {
                                        visible: !!activeRow.meta.supportsCookie && !activeRow.showCookieInline
                                        text: activeRow.cookieExpanded ? qsTr("Hide cookie") : qsTr("Manual cookie…")
                                        onClicked: activeRow.cookieExpanded = !activeRow.cookieExpanded
                                    }
                                }

                                // Inline API key input for providers supporting config API keys
                                RowLayout {
                                    visible: !!activeRow.meta.supportsApiKey
                                    Layout.fillWidth: true
                                    spacing: 6
                                    TextField {
                                        id: apiKeyInput
                                        Layout.fillWidth: true
                                        echoMode: TextInput.Password
                                        selectByMouse: true
                                        placeholderText: activeRow.cred.hasApiKey
                                            ? qsTr("API key saved (enter new key to replace)")
                                            : qsTr("Enter API key")
                                        onAccepted: if (text.trim() !== "") {
                                            desktop.saveProviderCredential(activeRow.providerId, "apiKey", text);
                                            text = "";
                                        }
                                    }
                                    Button {
                                        text: qsTr("Save")
                                        enabled: apiKeyInput.text.trim() !== ""
                                        onClicked: {
                                            desktop.saveProviderCredential(activeRow.providerId, "apiKey", apiKeyInput.text);
                                            apiKeyInput.text = "";
                                        }
                                    }
                                    Button {
                                        visible: !!activeRow.cred.hasApiKey
                                        text: qsTr("Clear")
                                        onClicked: desktop.clearProviderCredential(activeRow.providerId, "apiKey")
                                    }
                                }

                                // Inline or expanded manual Cookie input
                                RowLayout {
                                    visible: !!activeRow.meta.supportsCookie && (activeRow.showCookieInline || activeRow.cookieExpanded)
                                    Layout.fillWidth: true
                                    spacing: 6
                                    TextField {
                                        id: cookieInput
                                        Layout.fillWidth: true
                                        echoMode: TextInput.Password
                                        selectByMouse: true
                                        placeholderText: activeRow.cred.hasCookie
                                            ? qsTr("Cookie saved (paste to replace)")
                                            : qsTr("Paste Cookie header")
                                        onAccepted: if (text.trim() !== "") {
                                            desktop.saveProviderCredential(activeRow.providerId, "cookie", text);
                                            text = "";
                                        }
                                    }
                                    Button {
                                        text: qsTr("Save")
                                        enabled: cookieInput.text.trim() !== ""
                                        onClicked: {
                                            desktop.saveProviderCredential(activeRow.providerId, "cookie", cookieInput.text);
                                            cookieInput.text = "";
                                        }
                                    }
                                    Button {
                                        visible: !!activeRow.cred.hasCookie
                                        text: qsTr("Clear")
                                        onClicked: desktop.clearProviderCredential(activeRow.providerId, "cookie")
                                    }
                                }

                                // Action feedback (sign-in started, missing CLI, credential saved/failed)
                                Label {
                                    visible: activeRow.feedbackText !== ""
                                    text: activeRow.feedbackText
                                    color: activeRow.descriptionColor
                                    font.pixelSize: 12
                                    wrapMode: Text.Wrap
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                }

                                // Setup / environment variable hint when available
                                Label {
                                    visible: text !== ""
                                    text: {
                                        var parts = [];
                                        if (activeRow.meta.setupHint) parts.push(activeRow.meta.setupHint);
                                        if (activeRow.meta.envVars && activeRow.meta.envVars.length)
                                            parts.push(qsTr("Env: %1").arg(activeRow.meta.envVars.join(", ")));
                                        return parts.join(" · ");
                                    }
                                    color: window.secondaryText
                                    font.pixelSize: 11
                                    wrapMode: Text.Wrap
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                }
                            }
                        }
                    }
                }

                Section {
                    visible: window.pane === 1
                    title: qsTr("Accounts")
                    SettingRow {
                        title: qsTr("Data source")
                        description: qsTr("Auto tries each supported source in order.")
                        ChoiceBox {
                            values: ["auto", "oauth", "cli", "api", "web"]
                            labels: [qsTr("Auto"), "OAuth", "CLI", "API", "Web"]
                            current: window.s.source
                            onPicked: value => window.save({source: value})
                        }
                    }
                    SettingRow {
                        title: qsTr("Show account identity")
                        description: qsTr("Display the signed-in email and organization.")
                        SettingSwitch { key: "showIdentity" }
                    }
                }

                Section {
                    visible: window.pane === 1
                    title: qsTr("Add providers")
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: searchRow.implicitHeight + 20
                        RowLayout {
                            id: searchRow
                            anchors.fill: parent
                            anchors.leftMargin: 16; anchors.rightMargin: 14
                            anchors.topMargin: 10; anchors.bottomMargin: 10
                            spacing: 6
                            TextField {
                                id: providerSearchField
                                objectName: "providerSearchField"
                                Layout.fillWidth: true
                                placeholderText: qsTr("Search providers…")
                                text: window.providerSearch
                                selectByMouse: true
                                onTextChanged: window.providerSearch = text
                            }
                            Button {
                                visible: window.providerSearch !== ""
                                text: qsTr("Clear")
                                onClicked: { window.providerSearch = ""; providerSearchField.text = ""; }
                            }
                        }
                    }
                    ListModel {
                        id: availableProviderModel
                        readonly property var rows: window.availableProviderRows

                        function sync() {
                            for (let index = 0; index < rows.length; ++index) {
                                const row = rows[index];
                                let existing = index;
                                while (existing < count && get(existing).providerId !== row.provider)
                                    ++existing;
                                if (existing === count) {
                                    insert(index, {providerId: row.provider, displayName: row.displayName});
                                } else {
                                    if (existing !== index)
                                        move(existing, index, 1);
                                    if (get(index).displayName !== row.displayName)
                                        setProperty(index, "displayName", row.displayName);
                                }
                            }
                            if (count > rows.length)
                                remove(rows.length, count - rows.length);
                        }

                        onRowsChanged: sync()
                        Component.onCompleted: sync()
                    }
                    Repeater {
                        model: availableProviderModel
                        SettingRow {
                            id: availableRow
                            required property string providerId
                            required property string displayName
                            readonly property var meta: window.providerMeta(providerId)
                            readonly property string tags: window.authSummary(meta)
                            title: displayName
                            description: tags !== "" ? qsTr("Hidden") + " · " + tags : qsTr("Hidden")
                            icon: "image://provider-icon/" + providerId + "?color=" + palette.windowText.toString().slice(1)
                            Switch {
                                checked: false
                                onToggled: window.setProviderEnabled(availableRow.providerId, true)
                            }
                        }
                    }
                    Item {
                        visible: availableProviderModel.count === 0
                        Layout.fillWidth: true
                        implicitHeight: 48
                        Label {
                            anchors.centerIn: parent
                            text: window.providerSearch.trim() !== ""
                                ? qsTr("No matching providers.")
                                : qsTr("All providers are enabled.")
                            color: window.secondaryText
                            font.pixelSize: 12
                        }
                    }
                }

                // Notifications
                Section {
                    visible: window.pane === 2
                    SettingRow {
                        title: qsTr("Notifications")
                        description: qsTr("Alert about low quota, resets, and outages.")
                        SettingSwitch { key: "notifications" }
                    }
                    SettingRow {
                        title: qsTr("Low quota threshold")
                        description: qsTr("Warn when remaining quota drops to this percentage.")
                        enabled: window.s.notifications || window.s.warningColors
                        SpinBox {
                            from: 1; to: 99; editable: true
                            value: window.s.notifyThreshold
                            textFromValue: (value, locale) => value + "%"
                            valueFromText: (text, locale) => parseInt(text)
                            onValueModified: window.save({notifyThreshold: value})
                        }
                    }
                    SettingRow {
                        title: qsTr("Highlight low quota")
                        description: qsTr("Color bars that are under the threshold.")
                        SettingSwitch { key: "warningColors" }
                    }
                }

                // Display
                Section {
                    visible: window.pane === 3
                    SettingRow {
                        title: qsTr("Show quota as")
                        description: qsTr("Percentage remaining or percentage used.")
                        ChoiceBox {
                            values: ["remaining", "used"]
                            labels: [qsTr("Remaining"), qsTr("Used")]
                            current: window.s.quotaDisplay
                            onPicked: value => window.save({quotaDisplay: value})
                        }
                    }
                    SettingRow {
                        title: qsTr("Reset time")
                        description: qsTr("How the next reset is written.")
                        ChoiceBox {
                            values: ["countdown", "absolute", "both"]
                            labels: [qsTr("Countdown"), qsTr("Date and time"), qsTr("Both")]
                            current: window.s.resetDisplay
                            onPicked: value => window.save({resetDisplay: value})
                        }
                    }
                    SettingRow {
                        title: qsTr("Show pace")
                        description: qsTr("Compare usage with the expected rate until reset.")
                        SettingSwitch { key: "showPace" }
                    }
                    SettingRow {
                        title: qsTr("Tray icon")
                        description: qsTr("Usage meters or the %1 logo.").arg(window.appName)
                        ChoiceBox {
                            values: ["meters", "icon"]
                            labels: [qsTr("Usage meters"), qsTr("Logo")]
                            current: window.s.trayStyle
                            onPicked: value => window.save({trayStyle: value})
                        }
                    }
                    SettingRow {
                        visible: !window.isWindows
                        title: qsTr("Follow Omarchy theme")
                        description: qsTr("Use the colors of the current Omarchy theme.")
                        SettingSwitch { key: "followOmarchyTheme" }
                    }
                    SettingRow {
                        visible: !window.isWindows
                        title: qsTr("Detailed bar")
                        description: qsTr("Show session, weekly and pace in the Omarchy bar.")
                        SettingSwitch { key: "showBarDetail" }
                    }
                }

                // Advanced
                Section {
                    visible: window.pane === 4
                    SettingRow {
                        title: window.appName + " CLI"
                        description: qsTr("Path to %1 used to fetch usage.").arg(window.isWindows ? "aibar-cli.exe" : "codexbar")
                        TextField {
                            id: executable
                            Layout.preferredWidth: 210
                            text: window.s.executable
                            selectByMouse: true
                            onEditingFinished: if (text.trim() !== window.s.executable) window.save({executable: text.trim()})
                        }
                    }
                    SettingRow {
                        visible: !window.isWindows
                        title: qsTr("Show tray icon")
                        description: qsTr("Optional when the Omarchy widget is used.")
                        SettingSwitch { key: "showTray" }
                    }
                }

                // About
                Section {
                    visible: window.pane === 5
                    SettingRow {
                        title: window.appName
                        description: qsTr("Version %1").arg(Qt.application.version)
                    }
                    SettingRow {
                        title: qsTr("Closing windows keeps %1 running").arg(window.appName)
                        description: qsTr("Quit from the tray menu.")
                    }
                }
                Item { Layout.preferredHeight: 20 }
            }
        }
    }

    Dialog {
        id: signOut
        property string provider: "codex"
        title: qsTr("Sign out of %1?").arg(Usage.providerName(provider))
        anchors.centerIn: parent
        implicitWidth: 360
        modal: true
        // Explicit buttons so their labels follow the app language (Qt's own translations aren't shipped).
        footer: DialogButtonBox {
            Button { text: qsTr("Cancel"); DialogButtonBox.buttonRole: DialogButtonBox.RejectRole }
            Button { text: qsTr("Sign Out"); DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole }
        }
        Label { text: qsTr("This signs out the provider CLI on this computer."); wrapMode: Text.Wrap; width: signOut.availableWidth }
        onAccepted: desktop.accountAction(provider, "logout")
    }

    // A titled card holding setting rows.
    component Section: ColumnLayout {
        property string title: ""
        default property alias rows: card.data
        Layout.fillWidth: true
        Layout.leftMargin: 28; Layout.rightMargin: 28; Layout.bottomMargin: 10
        spacing: 6
        Label {
            visible: parent.title !== ""
            text: parent.title
            font.weight: Font.DemiBold
            Layout.topMargin: 6
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: card.implicitHeight
            radius: 8
            color: window.cardColor
            border.color: window.dividerColor
            ColumnLayout { id: card; width: parent.width; spacing: 0 }
        }
    }

    component SettingRow: Item {
        id: row
        property string title
        property string description
        property string icon: ""
        property color descriptionColor: window.secondaryText
        readonly property bool stacked: controlRow.implicitWidth >= 140 && width - controlRow.implicitWidth < 250
        default property alias controls: controlRow.data
        Layout.fillWidth: true
        implicitHeight: Math.max(56, rowLayout.implicitHeight + 22)
        Rectangle {
            anchors.top: parent.top; width: parent.width; height: 1
            color: window.dividerColor
            visible: row.y > 0
        }
        GridLayout {
            id: rowLayout
            anchors.fill: parent
            anchors.leftMargin: 16; anchors.rightMargin: 14
            anchors.topMargin: 11; anchors.bottomMargin: 11
            columns: 3; columnSpacing: 12; rowSpacing: 8
            Image {
                id: rowIcon
                visible: row.icon !== "" && status === Image.Ready
                source: row.icon
                sourceSize: Qt.size(40, 40)
                Layout.preferredWidth: 20; Layout.preferredHeight: 20
            }
            ColumnLayout {
                id: textColumn
                Layout.row: 0; Layout.column: rowIcon.visible ? 1 : 0
                Layout.columnSpan: row.stacked ? (rowIcon.visible ? 2 : 3) : (rowIcon.visible ? 1 : 2)
                Layout.fillWidth: true
                spacing: 2
                Label { text: row.title; Layout.fillWidth: true; elide: Text.ElideRight; textFormat: Text.PlainText }
                Label {
                    visible: text !== ""
                    text: row.description
                    color: row.descriptionColor
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                }
            }
            RowLayout {
                id: controlRow
                Layout.row: row.stacked ? 1 : 0
                Layout.column: row.stacked ? 0 : 2
                Layout.columnSpan: row.stacked ? 3 : 1
                Layout.alignment: row.stacked ? Qt.AlignLeft : Qt.AlignRight
                spacing: 6
            }
        }
    }

    // A switch bound to one boolean setting.
    component SettingSwitch: Switch {
        required property string key
        checked: !!window.s[key]
        onToggled: {
            var change = {}; change[key] = checked;
            window.save(change);
            checked = Qt.binding(() => !!window.s[key]);
        }
    }

    // A dropdown mapping display labels to stored values.
    component ChoiceBox: ComboBox {
        property var values: []
        property var labels: []
        property var current
        signal picked(var value)
        Layout.preferredWidth: 200
        model: labels
        currentIndex: Math.max(0, values.indexOf(current))
        // Replacing the model array during retranslation resets ComboBox.currentIndex to 0.
        onModelChanged: currentIndex = Qt.binding(() => Math.max(0, values.indexOf(current)))
        onActivated: index => {
            picked(values[index]);
            currentIndex = Qt.binding(() => Math.max(0, values.indexOf(current)));
        }
    }
}
