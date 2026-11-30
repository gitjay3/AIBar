import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../Shared/Usage.js" as Usage

ApplicationWindow {
    id: window
    readonly property string appName: Qt.platform.os === "windows" ? "AIBar" : "CodexBar"
    title: showingSpending ? qsTr("Spending details") : qsTr("Usage")
    width: 820; height: 700
    minimumWidth: 360; minimumHeight: 280
    property int selectedTab: 0
    readonly property bool showingSpending: selectedTab === 1
    readonly property var spendingRows: showingSpending && desktop.settings.showCosts
        ? desktop.spending.filter(row => row.error || (row.chart && row.chart.points.length) ||
            [row.today, row.month, row.tokens, row.input, row.output, row.cached].some(value => Usage.number(value) !== null))
        : []
    readonly property bool shortLayout: height < 480
    readonly property bool refreshing: selectedTab === 0 ? desktop.busy : desktop.costBusy
    function refreshCurrent() {
        if (selectedTab === 0) desktop.refresh();
        else desktop.refreshCosts();
    }
    onClosing: function(event) { event.accepted = false; hide(); }
    Shortcut { sequence: "Ctrl+R"; onActivated: window.refreshCurrent() }
    Shortcut { sequence: "Ctrl+,"; onActivated: desktop.showWindow("settings") }
    Shortcut { sequence: "Ctrl+Q"; onActivated: Qt.quit() }
    Shortcut { sequence: "Escape"; onActivated: window.hide() }
    header: ToolBar {
        RowLayout {
            anchors.fill: parent; anchors.margins: 10
            Label { text: window.appName; font.pixelSize: 22; font.bold: true; Layout.fillWidth: true }
            ToolButton {
                text: qsTr("Menu")
                onClicked: appMenu.open()
                Menu {
                    id: appMenu
                    MenuItem { text: qsTr("Copy summary"); enabled: desktop.entries.length > 0; onTriggered: desktop.copySummary() }
                    MenuItem {
                        text: qsTr("Spending details")
                        enabled: !window.showingSpending && desktop.settings.showCosts
                        onTriggered: desktop.showWindow("spending")
                    }
                    MenuSeparator {}
                    MenuItem { text: qsTr("Quit %1").arg(window.appName); onTriggered: Qt.quit() }
                }
            }
            ToolButton { text: qsTr("Settings…"); onClicked: desktop.showWindow("settings") }
        }
        implicitHeight: window.shortLayout ? 48 : 64
    }
    ColumnLayout {
        anchors.fill: parent; anchors.margins: window.width < 500 || window.shortLayout ? 12 : 20
        spacing: window.shortLayout ? 8 : 12
        ToolButton {
            visible: window.showingSpending
            text: qsTr("Usage")
            onClicked: desktop.showWindow("usage")
        }
        Label {
            Layout.fillWidth: true; wrapMode: Text.Wrap
            visible: window.selectedTab === 0
            text: desktop.error || (desktop.busy ? qsTr("Refreshing usage…") : desktop.stale ? qsTr("Usage is out of date") :
                desktop.updated ? qsTr("Updated %1").arg(desktop.updated) : qsTr("Waiting for usage…"))
        }
        ScrollView {
            id: scroll
            Layout.fillWidth: true; Layout.fillHeight: true
            clip: true
            contentWidth: availableWidth
            ColumnLayout {
                width: scroll.availableWidth
                spacing: 16
                GridLayout {
                    visible: window.selectedTab === 0
                    Layout.fillWidth: true
                    columns: scroll.availableWidth >= 776 ? 2 : 1
                    columnSpacing: 16; rowSpacing: 16
                    Repeater {
                        model: window.selectedTab === 0 ? desktop.entries : []
                        UsageCard {
                            required property var modelData
                            Layout.minimumWidth: Math.min(380, scroll.availableWidth)
                            Layout.preferredWidth: 380
                            Layout.alignment: Qt.AlignTop
                            entry: modelData
                        }
                    }
                }
                Label {
                    visible: window.selectedTab === 1 && !window.shortLayout
                    Layout.fillWidth: true; wrapMode: Text.Wrap
                    text: qsTr("Estimated from local Codex and Claude session logs.")
                    opacity: 0.7
                }
                Label {
                    visible: window.selectedTab === 1 && text !== ""
                    Layout.fillWidth: true; wrapMode: Text.Wrap
                    text: !desktop.settings.showCosts ? qsTr("Enable local spending in Settings.")
                        : desktop.costBusy ? qsTr("Reading local history…")
                        : desktop.costError || (window.spendingRows.length ? "" : qsTr("No spending records to display."))
                }
                Repeater {
                    model: window.spendingRows
                    Frame {
                        required property var modelData
                        Layout.fillWidth: true; padding: 14
                        ColumnLayout {
                            width: parent.width; spacing: 12
                            Label { text: Usage.providerName(modelData.provider); font.pixelSize: 18; font.bold: true }
                            Label { text: Usage.provenance(modelData.provenance); opacity: 0.65; Layout.fillWidth: true; wrapMode: Text.Wrap }
                            Label { text: modelData.error; visible: text !== ""; Layout.fillWidth: true; wrapMode: Text.Wrap }
                            Label {
                                visible: Usage.number(modelData.today) !== null || Usage.number(modelData.month) !== null
                                text: qsTr("Today %1").arg(Usage.money(modelData.today)) + " · " +
                                    qsTr("Last 30 days %1").arg(Usage.money(modelData.month))
                                font.pixelSize: 18; Layout.fillWidth: true; wrapMode: Text.Wrap
                            }
                            Label { visible: Usage.number(modelData.tokens) !== null; text: qsTr("%1 tokens").arg(Usage.count(modelData.tokens)) }
                            Label {
                                visible: [modelData.input, modelData.output, modelData.cached].some(value => Usage.number(value) !== null)
                                Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.7
                                text: qsTr("Input %1 · Output %2 · Cached %3").arg(Usage.count(modelData.input))
                                    .arg(Usage.count(modelData.output)).arg(Usage.count(modelData.cached))
                            }
                            Label { text: modelData.coverage; opacity: 0.7; Layout.fillWidth: true; wrapMode: Text.Wrap }
                            UsageChart { Layout.fillWidth: true; chart: modelData.chart }
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Button { text: window.refreshing ? qsTr("Refreshing…") : qsTr("Refresh"); enabled: !window.refreshing && (!window.showingSpending || desktop.settings.showCosts); onClicked: window.refreshCurrent() }
            Item { Layout.fillWidth: true }
            Button { text: qsTr("Close"); onClicked: window.hide() }
        }
    }
}
