import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../Shared/Usage.js" as Usage

Frame {
    id: root
    required property var entry
    property color accent: palette.highlight
    property bool extraDetailsExpanded: false
    padding: 14
    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + topPadding + bottomPadding
    ColumnLayout {
        id: content
        width: parent.width
        spacing: 12
        RowLayout {
            Layout.fillWidth: true
            Label { text: Usage.providerName(root.entry.provider); font.bold: true; font.pixelSize: 18; Layout.fillWidth: true; wrapMode: Text.Wrap }
            Label {
                text: root.entry.plan || ""
                opacity: 0.65
                Layout.minimumWidth: Math.min(implicitWidth, content.width / 2)
                Layout.maximumWidth: content.width / 2
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
        }
        Label {
            text: root.entry.accountLabel || ""
            visible: text !== ""
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
        Label { text: root.entry.status || ""; visible: text !== ""; Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.7 }
        Label { text: root.entry.error || ""; visible: text !== ""; Layout.fillWidth: true; wrapMode: Text.Wrap }
        Repeater {
            model: Usage.displayWindows(root.entry)
            ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: modelData.label; Layout.fillWidth: true; wrapMode: Text.Wrap; textFormat: Text.PlainText }
                    Label {
                        text: (desktop.settings.quotaDisplay === "used" ? qsTr("%1% used") : qsTr("%1% left"))
                            .arg(Usage.quotaValue(modelData.remaining, desktop.settings.quotaDisplay))
                        font.bold: true
                    }
                }
                ProgressBar { Layout.fillWidth: true; from: 0; to: 100; value: Usage.quotaValue(modelData.remaining, desktop.settings.quotaDisplay); palette.highlight: desktop.settings.warningColors && modelData.remaining <= desktop.settings.notifyThreshold ? "#d97732" : root.accent }
                Label { text: Usage.resetText(modelData.resetsAt, clock.now, desktop.settings.resetDisplay, modelData.remaining); visible: text !== ""; opacity: 0.65; Layout.fillWidth: true; wrapMode: Text.Wrap }
                Label { text: modelData.pace || ""; visible: desktop.settings.showPace && text !== ""; Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.7 }
            }
        }
        ColumnLayout {
            id: cardExtraDetails
            readonly property bool hasCredits: root.entry.credits !== null && root.entry.credits !== undefined
            readonly property var extra: root.entry.extraUsage || null
            readonly property string extraTitle: extra && extra.balance !== null && extra.balance !== undefined
                ? qsTr("Balance") : qsTr("Extra usage")
            readonly property string rawExtraText: Usage.extraUsageText(extra, qsTr("%1 remaining"))
            readonly property string amountText: rawExtraText !== "" ? extraTitle + ": " + rawExtraText : ""
            readonly property bool hasExtra: amountText !== ""
            readonly property string toggleTitle: hasCredits && hasExtra
                ? qsTr("Credits & extra usage")
                : hasCredits ? qsTr("Credits") : extraTitle
            visible: hasCredits || hasExtra
            Layout.fillWidth: true
            spacing: 6
            Button {
                Layout.fillWidth: true
                flat: true
                onClicked: root.extraDetailsExpanded = !root.extraDetailsExpanded
                contentItem: Label {
                    text: (root.extraDetailsExpanded ? "▾ " : "▸ ") + cardExtraDetails.toggleTitle
                    opacity: 0.75
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }
            ColumnLayout {
                visible: root.extraDetailsExpanded
                Layout.fillWidth: true
                Layout.leftMargin: 12
                spacing: 4
                Label {
                    text: qsTr("Credits") + ": " + qsTr("%1 remaining").arg(String(root.entry.credits))
                    visible: cardExtraDetails.hasCredits
                }
                Label {
                    text: cardExtraDetails.amountText
                    visible: cardExtraDetails.hasExtra
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                }
            }
        }
        Repeater {
            model: root.entry.details || []
            ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                Label { text: modelData.title; visible: text !== ""; font.bold: true }
                Repeater {
                    model: modelData.rows
                    Label {
                        required property var modelData
                        Layout.fillWidth: true
                        text: modelData.label + ": " + modelData.value + (modelData.secondaryValue ? " · " + modelData.secondaryValue : "")
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                    }
                }
                UsageChart { Layout.fillWidth: true; chart: modelData.chart; accent: root.accent }
            }
        }
    }
    Timer { id: clock; property double now: Date.now(); interval: 30000; running: root.visible; repeat: true; triggeredOnStart: true; onTriggered: now = Date.now() }
}
